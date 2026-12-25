// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_test/flutter_test.dart';

/// 网关层错误（502 之类）要翻成人话，而不是把「Bad Gateway」原样丢给用户。
void main() {
  late HttpServer server;
  late DeckClient client;
  late int status;
  late String reason;

  setUp(() async {
    status = 200;
    reason = 'OK';
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      req.response.statusCode = status;
      req.response.reasonPhrase = reason;
      req.response.headers.contentType = ContentType.html;
      req.response.write(status == 200 ? '[]' : '<html>error</html>');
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

  Future<DeckException> fail(int code, String phrase) async {
    status = code;
    reason = phrase;
    try {
      await client.fetchBoards();
    } on DeckException catch (e) {
      return e;
    }
    throw StateError('期望抛 DeckException，实际请求成功了');
  }

  test('502 显示「服务器暂时不可用」并保留状态码', () async {
    final e = await fail(502, 'Bad Gateway');
    expect(e.statusCode, 502);
    expect(e.message, DeckStrings.current.errorServerUnavailable(502));
    expect(e.message, contains('502'));
    // 不该把 nginx 的裸状态文案直接甩出来。
    expect(e.message, isNot(contains('Bad Gateway')));
  });

  test('503 / 504 同样按服务器不可用处理', () async {
    expect((await fail(503, 'Service Unavailable')).statusCode, 503);
    expect((await fail(504, 'Gateway Timeout')).statusCode, 504);
  });

  test('4xx 仍然按原语义映射，不受影响', () async {
    final e = await fail(401, 'Unauthorized');
    expect(e.message, DeckStrings.current.errorUnauthorized);
  });
}
