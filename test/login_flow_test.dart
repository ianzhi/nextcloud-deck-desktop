// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/login_flow.dart';
import 'package:flutter_test/flutter_test.dart';

/// 用本地 HttpServer 模拟 Login Flow v2 的两次交互，
/// 验证「拿登录地址 → 轮询 404 → 授权成功后拿到应用密码」这条链路。
void main() {
  late HttpServer server;
  late String base;
  var pollCount = 0;
  var approveAfter = 2;

  setUp(() async {
    pollCount = 0;
    approveAfter = 2;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = 'http://127.0.0.1:${server.port}';
    server.listen((req) async {
      final path = req.uri.path;
      req.response.headers.contentType = ContentType.json;
      if (path == '/index.php/login/v2' && req.method == 'POST') {
        req.response.statusCode = 200;
        req.response.write(jsonEncode({
          'poll': {
            'token': 'tok-123',
            'endpoint': '$base/index.php/login/v2/poll',
          },
          'login': '$base/index.php/login/flow',
        }));
      } else if (path == '/index.php/login/v2/poll') {
        final body = await utf8.decoder.bind(req).join();
        expect(body, contains('token=tok-123'));
        pollCount++;
        if (pollCount < approveAfter) {
          req.response.statusCode = 404;
          req.response.write('{}');
        } else {
          req.response.statusCode = 200;
          req.response.write(jsonEncode({
            'server': base,
            'loginName': 'ianzhi',
            'appPassword': 'app-pass-XYZ',
          }));
        }
      } else {
        req.response.statusCode = 400;
      }
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  test('start() 解析出授权地址与轮询端点', () async {
    final flow = NextcloudLoginFlow(serverUrl: base);
    final session = await flow.start();
    expect(session.token, 'tok-123');
    expect(session.loginUrl.toString(), '$base/index.php/login/flow');
    expect(session.pollEndpoint.toString(), '$base/index.php/login/v2/poll');
  });

  test('未授权时 poll() 返回 null，授权后返回凭据', () async {
    final flow = NextcloudLoginFlow(serverUrl: base);
    final session = await flow.start();

    expect(await flow.poll(session), isNull);

    final creds = await flow.poll(session);
    expect(creds, isNotNull);
    expect(creds!.loginName, 'ianzhi');
    expect(creds.appPassword, 'app-pass-XYZ');
    expect(creds.serverUrl, base);
  });

  test('地址不是 Nextcloud 时给出可读错误', () async {
    final flow = NextcloudLoginFlow(serverUrl: '$base/nope');
    await expectLater(flow.start(), throwsA(isA<Exception>()));
  });
}
