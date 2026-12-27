// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'package:flutter_nc_deck/src/core/comment_threads.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

DeckComment comment({String actor = 'bob', int id = 1, bool pending = false}) =>
    DeckComment(
      id: id,
      cardId: 9,
      message: '原文',
      actorId: actor,
      actorDisplayName: actor,
      createdAt: DateTime(2026, 12, 1),
      pending: pending,
    );

void main() {
  test('只有自己的评论才有编辑入口', () {
    expect(canEditComment(comment(actor: 'ianzhi'), 'ianzhi'), isTrue);
    // 别人的评论：服务端会 403，界面干脆不给入口。
    expect(canEditComment(comment(actor: 'bob'), 'ianzhi'), isFalse);
    // 还没推上去的本地评论先别编辑。
    expect(canEditComment(comment(actor: 'ianzhi', pending: true), 'ianzhi'),
        isFalse);
    expect(canEditComment(comment(actor: 'ianzhi'), ''), isFalse);
    expect(
        canEditComment(
            const DeckComment(
              id: 2,
              cardId: 9,
              message: 'x',
              actorId: '',
              actorDisplayName: '',
            ),
            'ianzhi'),
        isFalse);
  });

  test('文案上限跟服务端一致（1000 字符）', () {
    expect(deckCommentMaxLength, 1000);
    expect(deckCommentPageSize, 50);
  });

  test('改别人的评论拿到 403 时映射成可读错误', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      req.response.headers.contentType = ContentType.json;
      req.response.statusCode = 403;
      req.response.write(jsonEncode({'message': 'You are not allowed'}));
      await req.response.close();
    });
    final client = DeckClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      username: 'ianzhi',
      appPassword: 'secret',
    );

    await expectLater(
      client.updateComment(9, 1, '我想改别人的'),
      throwsA(isA<DeckException>()
          .having((e) => e.statusCode, 'statusCode', 403)),
    );
  });
}
