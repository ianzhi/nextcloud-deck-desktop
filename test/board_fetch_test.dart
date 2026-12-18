// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// 用本地 HTTP 服务器模拟**真实 Deck 的接口形状**：
/// `GET /boards/{id}` 只返回看板元数据（不含 stacks），
/// 列与卡片必须走 `GET /boards/{id}/stacks`。
/// 之前只调了前者，结果是真实服务器上「看板没有卡片」。
void main() {
  late HttpServer server;
  late String baseUrl;
  final requests = <String>[];
  final cardPostBodies = <Map<String, dynamic>>[];

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}';
    requests.clear();
    cardPostBodies.clear();

    server.listen((req) async {
      final path = req.uri.path;
      requests.add('${req.method} $path');
      const prefix = '/index.php/apps/deck/api/v1.0';

      if (req.method == 'GET' && path == '$prefix/boards') {
        return _json(req, [
          {
            'id': 7,
            'title': '亚马逊运营',
            'color': 'FF7A00',
            'archived': false,
            'labels': [],
          }
        ]);
      }

      // 看板详情：真实接口只有元数据，没有 stacks。
      if (req.method == 'GET' && path == '$prefix/boards/7') {
        return _json(req, {
          'id': 7,
          'title': '亚马逊运营',
          'color': 'FF7A00',
          'archived': false,
          'labels': [
            {'id': 3, 'title': '合规', 'color': 'FF5F57'},
          ],
          'permissions': {'PERMISSION_READ': true},
        });
      }

      // 列 + 卡片。
      if (req.method == 'GET' && path == '$prefix/boards/7/stacks') {
        return _json(req, [
          {
            'id': 11,
            'title': '待办',
            'boardId': 7,
            'order': 1,
            'lastModified': 1700000000,
            'cards': [
              {
                'id': 101,
                'stackId': 11,
                'title': '韩国站 VAT 资料补齐',
                'description': '先看差评共性。',
                'type': 'plain',
                'order': 1,
                'lastModified': 1700000001,
                'archived': false,
                'duedate': '2026-12-20T00:00:00+00:00',
                'labels': [
                  {'id': 3, 'title': '合规', 'color': 'FF5F57'},
                ],
                'assignedUsers': null,
                'commentsCount': 2,
                'attachmentCount': 1,
              },
              {
                'id': 102,
                'stackId': 11,
                'title': '已归档的卡',
                'description': null,
                'type': 'plain',
                'order': 2,
                'lastModified': 1700000002,
                'archived': true,
                'duedate': null,
                'labels': null,
              },
            ],
          },
          {
            'id': 12,
            'title': '进行中',
            'boardId': 7,
            'order': 2,
            'cards': [],
          },
        ]);
      }

      // 新建卡片：校验必填字段，并回显创建结果。
      if (req.method == 'POST' && path == '$prefix/boards/7/stacks/11/cards') {
        final raw = await utf8.decoder.bind(req).join();
        final body = raw.isEmpty
            ? <String, dynamic>{}
            : Map<String, dynamic>.from(jsonDecode(raw) as Map);
        cardPostBodies.add(body);
        if (body['title'] == null ||
            body['type'] == null ||
            body['order'] == null) {
          return _json(req, {'message': 'title, type and order are required'},
              status: 400);
        }
        return _json(req, {
          'id': 999,
          'stackId': 11,
          'title': body['title'],
          'description': body['description'] ?? '',
          'type': body['type'],
          'order': body['order'],
          'lastModified': 1700000100,
          'archived': false,
          'duedate': body['duedate'],
          'labels': null,
        });
      }

      return _json(req, {'message': 'not found', 'path': path}, status: 404);
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('fetchBoard 合并详情与 /stacks，卡片能解析出来', () async {
    final client = DeckClient(
      baseUrl: baseUrl,
      username: 'ianzhi',
      appPassword: 'x',
    );
    final board = await client.fetchBoard(7);

    expect(board.title, '亚马逊运营');
    expect(board.labels.single.title, '合规');
    expect(board.stacks.length, 2);
    expect(board.activeStacks.map((s) => s.title), ['待办', '进行中']);

    final todo = board.stacks.first;
    expect(todo.cards.length, 2);
    expect(todo.activeCards.length, 1, reason: '归档卡片不显示');
    expect(todo.activeCards.single.title, '韩国站 VAT 资料补齐');
    expect(todo.activeCards.single.labels.single.title, '合规');
    expect(todo.activeCards.single.dueDate, isNotNull);

    // 两个接口都必须被调用，不能只调详情。
    expect(requests, contains('GET /index.php/apps/deck/api/v1.0/boards/7'));
    expect(
        requests, contains('GET /index.php/apps/deck/api/v1.0/boards/7/stacks'));
  });

  test('新建卡片请求体带 title / type / order，并接在已有 order 后面', () async {
    final client = DeckClient(
      baseUrl: baseUrl,
      username: 'ianzhi',
      appPassword: 'x',
    );
    final board = await client.fetchBoard(7);
    final stack = board.stacks.first;

    final created = await client.createCard(
      boardId: board.id,
      stackId: stack.id,
      title: '新卡',
      order: stack.nextCardOrder,
    );

    expect(created.id, 999);
    expect(created.title, '新卡');
    expect(cardPostBodies.single['type'], 'plain');
    expect(cardPostBodies.single['order'], 3, reason: '已有 order 1/2，新卡是 3');
    expect(cardPostBodies.single.containsKey('duedate'), isFalse);
  });
}

Future<void> _json(HttpRequest req, Object body, {int status = 200}) async {
  req.response
    ..statusCode = status
    ..headers.contentType = ContentType.json
    ..write(jsonEncode(body));
  await req.response.close();
}
