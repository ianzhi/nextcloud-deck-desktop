// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// 评论和活动都不是 `/index.php/apps/deck/api/v1.0/...` 那套 REST，
/// 评论在 OCS 组里，活动在 activity 应用里。这里用一个真实的本地 HTTP 服务
/// 校验「路径对不对 + 响应解不解得开」，比 mock 掉 HTTP 层可信。
void main() {
  late HttpServer server;
  late DeckClient client;
  final seen = <String>[];

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    client = DeckClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      username: 'ianzhi',
      appPassword: 'secret',
    );

    server.listen((req) async {
      seen.add('${req.method} ${req.uri.path}${req.uri.query.isEmpty ? '' : '?${req.uri.query}'}');
      final body = await utf8.decoder.bind(req).join();
      req.response.headers.contentType = ContentType.json;

      if (req.method == 'PUT' &&
          req.uri.path ==
              '/ocs/v2.php/apps/deck/api/v1.0/cards/9/comments/1') {
        final parsed = jsonDecode(body) as Map<String, dynamic>;
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'status': 'ok', 'statuscode': 200},
            'data': {
              'id': 1,
              'message': parsed['message'],
              'actorId': 'bob',
              'actorDisplayName': 'Bob',
              'creationDateTime': '2026-12-01T10:00:00+00:00',
              'parentId': 0,
            },
          },
        }));
      } else if (req.uri.path ==
          '/ocs/v2.php/apps/deck/api/v1.0/cards/9/comments') {
        if (req.method == 'GET') {
          // 第 2 页给一条更早的，用来验证 offset 真的传下去了。
          if (req.uri.queryParameters['offset'] == '50') {
            req.response.write(jsonEncode({
              'ocs': {
                'meta': {'status': 'ok', 'statuscode': 200},
                'data': [
                  {
                    'id': 100,
                    'message': '很久以前那条',
                    'actorId': 'alice',
                    'actorDisplayName': 'Alice',
                    'creationDateTime': '2026-11-01T10:00:00+00:00',
                    'parentId': 0,
                  },
                ],
              },
            }));
            await req.response.close();
            return;
          }
          req.response.write(jsonEncode({
            'ocs': {
              'meta': {'status': 'ok', 'statuscode': 200},
              'data': [
                {
                  'id': 1,
                  'message': '第一条评论',
                  'actorId': 'bob',
                  'actorDisplayName': 'Bob',
                  'creationDateTime': '2026-12-01T10:00:00+00:00',
                  'parentId': 0,
                },
              ],
            },
          }));
        } else {
          final parsed = jsonDecode(body) as Map<String, dynamic>;
          req.response.write(jsonEncode({
            'ocs': {
              'meta': {'status': 'ok', 'statuscode': 200},
              'data': {
                'id': 2,
                'message': parsed['message'],
                'actorId': 'ianzhi',
                'actorDisplayName': 'ianzhi',
                'creationDateTime': '2026-12-18T02:00:00+00:00',
                'parentId': parsed['parentId'] ?? 0,
              },
            },
          }));
        }
      } else if (req.uri.path ==
          '/ocs/v2.php/apps/activity/api/v2/activity/deck') {
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'status': 'ok', 'statuscode': 200},
            'data': [
              {
                'activity_id': 25026,
                'subject': '您在面板 A 上的列表 B 中创建了卡片 C',
                'subject_rich': [
                  '您在面板 {board} 上的列表 {stack} 中创建了卡片 {card}',
                  {
                    'board': {'type': 'highlight', 'id': '1', 'name': 'A'},
                    'stack': {'type': 'highlight', 'id': '2', 'name': 'B'},
                    'card': {
                      'type': 'highlight',
                      'id': '9',
                      'name': 'C',
                      'link': 'https://example.com/card/9',
                    },
                  },
                ],
                'user': 'ianzhi',
                'datetime': '2026-12-18T01:00:00+00:00',
              },
            ],
          },
        }));
      } else {
        req.response.statusCode = 404;
        req.response.write('{}');
      }
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('评论走 OCS 前缀并解析 actor / 时间 / 回复关系', () async {
    final comments = await client.fetchComments(9);
    expect(seen.last, startsWith('GET /ocs/v2.php/apps/deck/api/v1.0/cards/9/comments'));
    expect(comments.single.message, '第一条评论');
    expect(comments.single.actorDisplayName, 'Bob');
    expect(comments.single.parentId, 0);
    expect(comments.single.createdAt, isNotNull);
  });

  test('翻页把 limit / offset 带给服务端', () async {
    final page = await client.fetchComments(9, offset: 50);
    expect(seen.last,
        'GET /ocs/v2.php/apps/deck/api/v1.0/cards/9/comments?limit=50&offset=50');
    expect(page.single.id, 100);
    expect(page.single.message, '很久以前那条');
  });

  test('改评论走 PUT 并返回服务端那份', () async {
    final updated = await client.updateComment(9, 1, '改过的内容');
    expect(seen.last,
        'PUT /ocs/v2.php/apps/deck/api/v1.0/cards/9/comments/1');
    expect(updated.id, 1);
    expect(updated.message, '改过的内容');
    expect(updated.actorId, 'bob');
  });

  test('发评论带上 message / parentId', () async {
    final created = await client.createComment(9, '我来了', parentId: 1);
    expect(created.message, '我来了');
    expect(created.parentId, 1);
  });

  test('活动来自 activity 应用，能取到 board/stack/card 三个对象', () async {
    final items = await client.fetchActivity();
    expect(seen.last, contains('/ocs/v2.php/apps/activity/api/v2/activity/deck'));
    expect(items.single.subject, contains('创建了卡片'));
    expect(items.single.card?.id, 9);
    expect(items.single.stack?.name, 'B');
  });

  test('队列里标记了 ocs 的写操作，重放时也走 OCS 前缀', () async {
    await client.replay(PendingOp(
      method: 'POST',
      path: '/cards/9/comments',
      body: {'message': '离线写的'},
      createdAt: DateTime.now(),
      ocs: true,
    ));
    expect(seen.last, 'POST /ocs/v2.php/apps/deck/api/v1.0/cards/9/comments');
  });

  test('PendingOp 序列化会带上 ocs 标记', () {
    final op = PendingOp(
      method: 'POST',
      path: '/cards/9/comments',
      body: {'message': 'x'},
      createdAt: DateTime.now(),
      ocs: true,
    );
    final back = PendingOp.fromJson(op.toJson());
    expect(back.ocs, isTrue);
    expect(back.path, '/cards/9/comments');
  });
}
