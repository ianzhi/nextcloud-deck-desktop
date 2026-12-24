// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// 板级设置在 OCS 的 config 路由上，key 直接拼进路径，body 是 `{"value": ...}`。
/// 这里用真实本地 HTTP 服务核对「路径 + body + 解析」，比 mock HTTP 层可信。
void main() {
  late HttpServer server;
  late DeckClient client;
  final seen = <String>[];
  final bodies = <String>[];

  setUp(() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    client = DeckClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      username: 'ianzhi',
      appPassword: 'secret',
    );
    seen.clear();
    bodies.clear();

    server.listen((req) async {
      seen.add('${req.method} ${req.uri.path}');
      final body = await utf8.decoder.bind(req).join();
      bodies.add(body);
      req.response.headers.contentType = ContentType.json;

      if (req.method == 'GET' &&
          req.uri.path == '/ocs/v2.php/apps/deck/api/v1.0/config/7') {
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'status': 'ok', 'statuscode': 200},
            'data': {
              'notify-due': 'assigned',
              'calendar': true,
              'cardIdBadge': false,
              'cardDetailsInModal': false,
            },
          },
        }));
      } else if (req.method == 'POST' &&
          req.uri.path.startsWith(
              '/ocs/v2.php/apps/deck/api/v1.0/config/7/')) {
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'status': 'ok', 'statuscode': 200},
            'data': {'status': 'ok'},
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

  test('读板设置走 /config/{boardId}，能解析出三种提醒策略', () async {
    final config = await client.fetchBoardConfig(7);
    expect(seen.last, 'GET /ocs/v2.php/apps/deck/api/v1.0/config/7');
    final settings = DeckBoardSettings.fromJson(config);
    expect(settings.notifyDue, 'assigned');
    expect(settings.calendar, isTrue);
  });

  for (final state in ['off', 'assigned', 'all']) {
    test('notify-due 写 $state：路径带 key，body 是 {"value": "$state"}', () async {
      await client.setBoardConfig(7, 'notify-due', state);
      expect(seen.last,
          'POST /ocs/v2.php/apps/deck/api/v1.0/config/7/notify-due');
      expect(jsonDecode(bodies.last), {'value': state});
    });
  }

  test('calendar 开关写布尔值，不要写成字符串', () async {
    await client.setBoardConfig(7, 'calendar', true);
    expect(seen.last,
        'POST /ocs/v2.php/apps/deck/api/v1.0/config/7/calendar');
    expect(jsonDecode(bodies.last), {'value': true});
  });

  test('未知的值按「关闭」处理，不要让界面显示成空', () {
    expect(DeckBoardSettings.fromJson({'notify-due': 'whatever'}).notifyDue,
        'off');
    expect(DeckBoardSettings.fromJson(const {}).notifyDue, 'off');
  });
}
