// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/unread_comments.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('details=true', () {
    late HttpServer server;
    late DeckClient client;
    final seen = <String>[];

    setUp(() async {
      seen.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      client = DeckClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        username: 'ianzhi',
        appPassword: 'secret',
      );
      server.listen((req) async {
        seen.add('${req.method} ${req.uri.path}?${req.uri.query}');
        await utf8.decoder.bind(req).join();
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode([
          {
            'id': 7,
            'title': '亚马逊运营',
            'color': '0082C9',
            'labels': [
              {'id': 1, 'title': '重要', 'color': 'FF0000'},
            ],
            'stacks': [
              {
                'id': 3,
                'title': '待办',
                'order': 0,
                'cards': [
                  {
                    'id': 9,
                    'title': '写周报',
                    'commentsCount': 4,
                    'commentsUnread': 2,
                    'overdue': true,
                  },
                ],
              },
            ],
          },
        ]));
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('默认不带 details，退回轻量清单（不含列）', () async {
      final boards = await client.fetchBoards();
      expect(seen.single, 'GET /index.php/apps/deck/api/v1.0/boards?');
      expect(boards.single.stacks, isEmpty);
    });

    test('details=true 一次带回列与卡片，未读/逾期也解析出来', () async {
      final boards = await client.fetchBoards(details: true);
      expect(seen.single,
          'GET /index.php/apps/deck/api/v1.0/boards?details=true');
      final card = boards.single.stacks.single.cards.single;
      expect(card.commentsUnread, 2);
      expect(card.overdue, isTrue);
      expect(boards.single.labels.single.title, '重要');
    });
  });

  group('未读评论聚合', () {
    DeckCard card(int id, {int unread = 0, bool archived = false}) => DeckCard(
          id: id,
          stackId: 1,
          title: '卡 $id',
          description: '',
          type: 'plain',
          order: 0,
          lastModified: 0,
          archived: archived,
          commentsUnread: unread,
        );

    DeckBoard board(String title,
            {List<DeckStack> stacks = const [], bool archived = false}) =>
        DeckBoard(
            id: title.hashCode, title: title, archived: archived, stacks: stacks);

    test('只算没归档的看板/列/卡，按未读条数从多到少', () {
      final hits = collectUnreadComments([
        board('A', stacks: [
          DeckStack(id: 1, boardId: 1, title: 'S1', order: 0, cards: [
            card(1, unread: 1),
            card(2),
            card(3, unread: 5),
            card(4, unread: 9, archived: true),
          ]),
          DeckStack(
              id: 2, boardId: 1, title: 'S2', order: 1, archived: true, cards: [
            card(5, unread: 7),
          ]),
        ]),
        board('B', archived: true, stacks: [
          DeckStack(id: 3, boardId: 2, title: 'S3', order: 0, cards: [
            card(6, unread: 8),
          ]),
        ]),
      ]);
      expect(hits.map((h) => h.card.id), [3, 1]);
      expect(totalUnreadComments(hits), 6);
    });

    test('没有未读时返回空，不塞占位行', () {
      expect(
          collectUnreadComments([
            board('A', stacks: [
              DeckStack(id: 1, boardId: 1, title: 'S', order: 0, cards: [
                card(1),
              ]),
            ]),
          ]),
          isEmpty);
    });
  });

  group('删通知', () {
    late HttpServer server;
    final seen = <String>[];

    setUp(() async {
      seen.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((req) async {
        seen.add('${req.method} ${req.uri.path}');
        req.response.headers.contentType = ContentType.json;
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'status': 'ok', 'statuscode': 200},
            'data': [],
          },
        }));
        await req.response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
    });

    test('走 notifications 应用（不是 Deck），路径带 id', () async {
      final client = DeckClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        username: 'ianzhi',
        appPassword: 'secret',
      );
      await client.deleteNotification(42);
      expect(seen.single,
          'DELETE /ocs/v2.php/apps/notifications/api/v2/notifications/42');
    });
  });
}
