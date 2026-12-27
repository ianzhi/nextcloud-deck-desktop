// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'package:flutter_nc_deck/src/core/board_session.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// 看板会话：登记 / 续期 / 关闭三个请求打到 OCS 的 session 路由，
/// 而且任何一步失败都不能把异常抛给界面。
void main() {
  late HttpServer server;
  late List<({String method, String path, Map<String, dynamic>? body})> calls;
  late DeckClient client;
  late int status;

  setUp(() async {
    calls = [];
    status = 200;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final raw = await utf8.decoder.bind(req).join();
      final body =
          raw.isEmpty ? null : jsonDecode(raw) as Map<String, dynamic>;
      calls.add((method: req.method, path: req.uri.path, body: body));
      req.response.headers.contentType = ContentType.json;
      if (status != 200) {
        req.response.statusCode = status;
        req.response.write('{}');
      } else if (req.uri.path.endsWith('/session/create')) {
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'status': 'ok', 'statuscode': 200},
            'data': {'token': 'T1'},
          },
        }));
      } else if (req.uri.path.contains('/attachments/')) {
        // 真实服务端回的就是这条附件（v1.1 里不包 attachment 层）。
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'status': 'ok', 'statuscode': 200},
            'data': {'id': 12, 'cardId': 9, 'title': '合同扫描件'},
          },
        }));
      } else {
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'status': 'ok', 'statuscode': 200},
            'data': [],
          },
        }));
      }
      await req.response.close();
    });
    client = DeckClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      username: 'ianzhi',
      appPassword: 'secret',
    );
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('create 走 PUT /ocs/.../session/create，body 只带 boardId', () async {
    final session = BoardSession(client: client, boardId: 7);
    await session.start();
    addTearDown(session.close);

    final call = calls.single;
    expect(call.method, 'PUT');
    expect(call.path, '/ocs/v2.php/apps/deck/api/v1.0/session/create');
    expect(call.body, {'boardId': 7});
    expect(session.token, 'T1');
  });

  test('续期带 token，关闭走 /session/close', () async {
    final session = BoardSession(
      client: client,
      boardId: 7,
      interval: const Duration(milliseconds: 20),
    );
    await session.start();
    await Future<void>.delayed(const Duration(milliseconds: 70));
    await session.close();

    final renew = calls.where((c) => c.path.endsWith('/session/sync')).toList();
    expect(renew, isNotEmpty);
    expect(renew.first.method, 'POST');
    expect(renew.first.body, {'boardId': 7, 'token': 'T1'});

    final close = calls.last;
    expect(close.path, '/ocs/v2.php/apps/deck/api/v1.0/session/close');
    expect(close.body, {'boardId': 7, 'token': 'T1'});
  });

  test('token 过期（404）时重新登记一次', () async {
    final session = BoardSession(
      client: client,
      boardId: 7,
      interval: const Duration(milliseconds: 20),
    );
    await session.start();
    // 第一次续期给 404。等它**真的发出去**再放手：靠固定延时等异步请求，
    // 在慢机器上会踩空（续期还没跑就切回 200，creates 永远只有 1 次）。
    status = 404;
    await _waitFor(() => calls.any((c) => c.path.endsWith('/session/sync')));
    // 之后恢复，重新 create 应该再出现一次。
    status = 200;
    await _waitFor(
      () => calls.where((c) => c.path.endsWith('/session/create')).length >= 2,
    );
    await session.close();

    final creates =
        calls.where((c) => c.path.endsWith('/session/create')).length;
    expect(creates, greaterThanOrEqualTo(2));
  });

  test('服务器不支持会话接口时安静失败，不抛异常', () async {
    status = 405;
    final session = BoardSession(client: client, boardId: 7);
    await session.start();
    expect(session.token, isNull);
    await session.close(); // 没有 token 时 close 什么都不发
    expect(calls.where((c) => c.path.endsWith('/session/close')), isEmpty);
  });

  group('导入与附件更新', () {
    test('getSystems 404 时返回空列表', () async {
      status = 404;
      expect(await client.fetchImportSystems(), isEmpty);
    });

    test('导入三件套原样发出去', () async {
      status = 200;
      await client.importBoard(
        system: 'trello',
        config: {'owner': 'ianzhi'},
        data: [
          {'name': '待办'},
        ],
      );
      final call = calls.last;
      expect(call.method, 'POST');
      expect(call.path, '/index.php/apps/deck/api/v1.0/boards/import');
      expect(call.body?['system'], 'trello');
      expect(call.body?['config'], {'owner': 'ianzhi'});
      expect(call.body?['data'], [
        {'name': '待办'},
      ]);
    });

    test('附件更新走 v1.1 的 PUT .../attachments/{id}', () async {
      status = 200;
      await client.updateAttachment(
        boardId: 7,
        stackId: 3,
        cardId: 9,
        attachmentId: 12,
        title: '合同扫描件',
      );
      final call = calls.last;
      expect(call.method, 'PUT');
      expect(call.path,
          '/index.php/apps/deck/api/v1.1/boards/7/stacks/3/cards/9/attachments/12');
      expect(call.body, {'title': '合同扫描件'});
    });
  });
}

/// 轮询等某个条件成立。
///
/// 这些用例等的是「请求真的发出去了」，用固定 `Future.delayed` 在慢机器上会
/// 踩空：延时够了但事件还没轮到，断言就提前跑了。
Future<void> _waitFor(
  bool Function() ready, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!ready()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('等不到条件成立（超过 ${timeout.inSeconds}s）');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}
