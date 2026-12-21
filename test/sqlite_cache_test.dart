// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SQLite 本地库', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('deck-sqlite-test');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('关掉重开还在：看板、评论、队列都落在 cache.db 里', () async {
      final board = DeckBoard(
        id: 7,
        title: '亚马逊运营',
        labels: const [DeckLabel(id: 1, title: '紧急', color: 'FF0000')],
        stacks: [
          DeckStack(
            id: 10,
            title: '今天',
            boardId: 7,
            order: 0,
            cards: [
              DeckCard(
                id: 100,
                stackId: 10,
                title: '查类目节点',
                description: 'BSR 180',
                type: 'plain',
                order: 0,
                lastModified: 1,
                archived: false,
                dueDate: DateTime(2026, 3, 1),
                labels: const [
                  DeckLabel(id: 1, title: '紧急', color: 'FF0000'),
                ],
              ),
            ],
          ),
        ],
      );

      final store = LocalStore(accountId: 'acc', root: dir);
      await store.writeBoard(board);
      await store.writeComments(100, const [
        DeckComment(
          id: 1,
          cardId: 100,
          message: '第一条',
          actorId: 'ianzhi',
          actorDisplayName: 'Ian',
        ),
      ]);
      await store.enqueue(PendingOp(
        method: 'PUT',
        path: '/boards/7/stacks/10/cards/100',
        body: const {'title': '改名'},
        createdAt: DateTime(2026, 1, 1),
      ));
      await store.close();

      // 新连接（等价于重启进程）能读回同一份数据。
      final reopened = LocalStore(accountId: 'acc', root: dir);
      addTearDown(reopened.close);
      expect((await reopened.readBoard(7))!.board.stacks.single.title, '今天');
      expect((await reopened.readComments(100))!.comments.single.message, '第一条');
      expect((await reopened.readQueue()).single.body!['title'], '改名');
    });

    test('看板清单按写入顺序读回，从未写过返回 null', () async {
      final store = LocalStore(accountId: 'acc', root: dir);
      addTearDown(store.close);

      expect(await store.readBoards(), isNull);
      await store.writeBoards(const [
        DeckBoard(id: 2, title: 'B'),
        DeckBoard(id: 1, title: 'A'),
      ]);
      expect((await store.readBoards())!.boards.map((b) => b.title), ['B', 'A']);
      // 空清单是「拉过但没看板」，和「没拉过」要能区分。
      await store.writeBoards(const []);
      expect((await store.readBoards())!.boards, isEmpty);
    });

    test('写看板是整体替换：删掉的卡片不会留在摊平表里', () async {
      final store = LocalStore(accountId: 'acc', root: dir);
      addTearDown(store.close);

      DeckCard card(int id, String title) => DeckCard(
            id: id,
            stackId: 10,
            title: title,
            description: '',
            type: 'plain',
            order: id,
            lastModified: 1,
            archived: false,
          );

      await store.writeBoard(DeckBoard(
        id: 1,
        title: '看板',
        stacks: [
          DeckStack(
            id: 10,
            title: '列',
            boardId: 1,
            order: 0,
            cards: [card(1, '第一'), card(2, '第二')],
          ),
        ],
      ));
      expect((await store.searchCards('第')).length, 2);

      await store.writeBoard(DeckBoard(
        id: 1,
        title: '看板',
        stacks: [
          DeckStack(
            id: 10,
            title: '列',
            boardId: 1,
            order: 0,
            cards: [card(1, '第一')],
          ),
        ],
      ));
      expect((await store.searchCards('第')).length, 1);
      expect((await store.readBoard(1))!.board.stacks.single.cards.length, 1);
    });

    test('删掉看板，清单里那一行也跟着没', () async {
      final store = LocalStore(accountId: 'acc', root: dir);
      addTearDown(store.close);

      await store.writeBoards(const [
        DeckBoard(id: 1, title: 'A'),
        DeckBoard(id: 2, title: 'B'),
      ]);
      await store.writeBoard(const DeckBoard(id: 1, title: 'A'));
      await store.writeBoard(const DeckBoard(id: 2, title: 'B'));

      await store.deleteBoard(1);

      final boards = (await store.readBoards())!.boards;
      expect(boards.map((b) => b.title), ['B']);
      expect(await store.readBoard(1), isNull);
      expect((await store.readBoard(2))!.board.title, 'B');
    });

    test('到期查询只返回没完成、没归档、到期的卡', () async {
      final store = LocalStore(accountId: 'acc', root: dir);
      addTearDown(store.close);

      DeckCard card(int id, String title, DateTime? due, {DateTime? done}) =>
          DeckCard(
            id: id,
            stackId: 10,
            title: title,
            description: '',
            type: 'plain',
            order: id,
            lastModified: 1,
            archived: false,
            dueDate: due,
            done: done,
          );

      await store.writeBoard(DeckBoard(
        id: 1,
        title: '看板',
        stacks: [
          DeckStack(
            id: 10,
            title: '列',
            boardId: 1,
            order: 0,
            cards: [
              card(1, '过期没做', DateTime(2026, 1, 1)),
              card(2, '做完了', DateTime(2026, 1, 1), done: DateTime(2026, 1, 2)),
              card(3, '还没到期', DateTime(2026, 12, 31)),
              card(4, '没有日期', null),
            ],
          ),
        ],
      ));

      final due = await store.cardsDueBefore(DateTime(2026, 6, 1));
      expect(due.map((c) => c.title), ['过期没做']);
      final all = await store.cardsDueBefore(
        DateTime(2026, 6, 1),
        includeDone: true,
      );
      expect(all.map((c) => c.title), ['过期没做', '做完了']);
    });

    test('v4 的 JSON 缓存会导入 cache.db，旧文件改名不再重复导入', () async {
      const boards = DeckBoard(
        id: 3,
        title: '老看板',
        stacks: [
          DeckStack(
            id: 30,
            title: '待办',
            boardId: 3,
            order: 0,
            cards: [
              DeckCard(
                id: 300,
                stackId: 30,
                title: '老卡片',
                description: '',
                type: 'plain',
                order: 0,
                lastModified: 1,
                archived: false,
              ),
            ],
          ),
        ],
      );
      await File('${dir.path}/boards.json').writeAsString(jsonEncode({
        'fetchedAt': '2026-01-01T00:00:00.000',
        'boards': [boards.toJson()],
      }));
      await File('${dir.path}/board-3.json').writeAsString(jsonEncode({
        'fetchedAt': '2026-01-02T00:00:00.000',
        'board': boards.toJson(),
      }));
      await File('${dir.path}/comments-300.json').writeAsString(jsonEncode({
        'fetchedAt': '2026-01-03T00:00:00.000',
        'comments': [
          {'id': 9, 'cardId': 300, 'message': '老评论', 'actorId': 'ianzhi'},
        ],
      }));
      await File('${dir.path}/queue.json').writeAsString(jsonEncode({
        'ops': [
          {'method': 'POST', 'path': '/boards/3/stacks', 'body': {'title': '新列'}},
        ],
      }));

      expect(await importLegacyJsonCache(dir), isEmpty);

      final store = LocalStore(accountId: 'acc', root: dir);
      addTearDown(store.close);
      final cached = await store.readBoard(3);
      expect(cached!.board.title, '老看板');
      expect(cached.fetchedAt, DateTime(2026, 1, 2));
      expect((await store.readComments(300))!.comments.single.message, '老评论');
      expect((await store.readQueue()).single.path, '/boards/3/stacks');
      expect((await store.readBoards())!.boards.single.title, '老看板');

      // 第二次导入：文件已经改名，什么都不做。
      expect(await importLegacyJsonCache(dir), isEmpty);
      expect(await File('${dir.path}/board-3.json').exists(), isFalse);
      expect(await File('${dir.path}/board-3.json.bak').exists(), isTrue);
    });

    test('坏掉的 JSON 文件不阻塞其它文件导入，并给出警告', () async {
      await File('${dir.path}/boards.json').writeAsString('{坏掉的');
      await File('${dir.path}/queue.json').writeAsString(jsonEncode({
        'ops': [
          {'method': 'PUT', 'path': '/boards/1', 'body': {'title': 'x'}},
        ],
      }));

      final warnings = await importLegacyJsonCache(dir);
      expect(warnings, hasLength(1));
      expect(warnings.single, contains('boards.json'));

      final store = LocalStore(accountId: 'acc', root: dir);
      addTearDown(store.close);
      expect(await store.readQueue(), hasLength(1));
    });
  });
}
