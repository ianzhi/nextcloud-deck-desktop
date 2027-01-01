// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/palette_query.dart';
import 'package:flutter_test/flutter_test.dart';

DeckLabel _label(int id, String title) =>
    DeckLabel(id: id, title: title, color: 'FF3B30');

DeckCard _card(
  int id,
  String title, {
  String description = '',
  int stackId = 21,
  List<DeckLabel> labels = const [],
  DateTime? dueDate,
  DateTime? done,
  bool archived = false,
}) =>
    DeckCard(
      id: id,
      stackId: stackId,
      title: title,
      description: description,
      type: 'plain',
      order: id,
      lastModified: 0,
      archived: archived,
      labels: labels,
      dueDate: dueDate,
      done: done,
    );

void main() {
  late Directory dir;
  late LocalStore store;

  final now = DateTime.now();

  final workBoard = DeckBoard(
    id: 1,
    title: '工作看板',
    labels: [_label(10, '紧急'), _label(11, '设计')],
    stacks: [
      DeckStack(
        id: 21,
        title: '待办',
        boardId: 1,
        order: 1,
        cards: [
          _card(
            101,
            '同步队列重试',
            description: '日历同步失败，需要退避重试',
            labels: [_label(10, '紧急')],
            dueDate: now.subtract(const Duration(hours: 2)),
          ),
          _card(102, '番茄钟统计', description: '本机报表与 CSV 导出'),
          _card(104, '本周已完成项', done: now, dueDate: now),
          _card(103, '已经不要的旧卡', archived: true),
        ],
      ),
    ],
  );

  final lifeBoard = DeckBoard(
    id: 2,
    title: '生活',
    stacks: [
      DeckStack(
        id: 22,
        title: '采购',
        boardId: 2,
        order: 1,
        cards: [_card(201, '买菜清单', stackId: 22)],
      ),
    ],
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-palette');
    store = LocalStore(accountId: 'palette', root: dir);
    await store.writeBoards([workBoard, lifeBoard]);
    await store.writeBoard(workBoard);
    await store.writeBoard(lifeBoard);
    await store.writeComments(102, [
      const DeckComment(
        id: 9001,
        cardId: 102,
        message: '记得对接 WebDAV 网盘目录',
        actorId: 'u1',
        actorDisplayName: '我',
      ),
    ]);
  });

  tearDown(() async {
    await store.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<Set<int>> idsOf(String raw) async =>
      (await store.searchPaletteCards(parsePaletteQuery(raw)))
          .map((h) => h.card.id)
          .toSet();

  group('全文检索', () {
    test('中文二元词命中标题与描述，默认排除归档卡', () async {
      expect(await idsOf('同步'), {101});
      // 103 是归档卡，默认查询不返回。
      expect(await idsOf('旧卡'), isEmpty);
      // 显式只看归档时能捞回。
      expect(await idsOf('旧卡 is:archived'), {103});
    });

    test('单字短词走 LIKE 回退也能命中', () async {
      expect(await idsOf('菜'), {201});
    });

    test('评论内容可检索并标记 matchedComment', () async {
      // 拉丁词走 FTS 前缀匹配（"webdav"*）。
      expect(await idsOf('WebDAV'), {102});
      final hits =
          await store.searchPaletteCards(parsePaletteQuery('对接'));
      final card102 = hits.where((h) => h.card.id == 102).toList();
      expect(card102, hasLength(1));
      expect(card102.single.matchedComment, isTrue);
    });

    test('评论被整体替换后，旧评论词不再命中', () async {
      await store.writeComments(102, [
        const DeckComment(
          id: 9002,
          cardId: 102,
          message: '改成纯本地统计，不联网',
          actorId: 'u1',
          actorDisplayName: '我',
        ),
      ]);
      expect(await idsOf('WebDAV'), isNot(contains(102)));
      expect(await idsOf('对接'), isNot(contains(102)));
      expect(await idsOf('本地统计'), contains(102));
    });
  });

  group('结构化过滤', () {
    test('label: 按标签名过滤', () async {
      expect(await idsOf('label:紧急'), {101});
      expect(await idsOf('label:不存在'), isEmpty);
    });

    test('due:overdue / due:none 与完成状态', () async {
      expect(await idsOf('due:overdue'), {101});
      final noDue = await idsOf('due:none');
      expect(noDue, containsAll([102, 201]));
      expect(noDue, isNot(contains(101)));

      expect(await idsOf('is:done'), {104});
      final open = await idsOf('is:open');
      expect(open, contains(101));
      expect(open, isNot(contains(104)));
    });

    test('board: 与 stack: 按名称过滤', () async {
      final inWork =
          await store.searchPaletteCards(const PaletteQuery(board: '工作'));
      expect(inWork.map((h) => h.card.id), containsAll([101, 102, 104]));
      expect(inWork.any((h) => h.boardId == 2), isFalse);

      final inTodo =
          await store.searchPaletteCards(const PaletteQuery(stack: '待办'));
      expect(inTodo.map((h) => h.card.id), contains(101));
      expect(inTodo.map((h) => h.card.id), isNot(contains(201)));
    });

    test('自由词与结构化条件是「且」', () async {
      // 101 有「同步」且紧急；102 无标签，不应出现。
      expect(await idsOf('同步 label:紧急'), {101});
      expect(await idsOf('统计 label:紧急'), isEmpty);
    });
  });

  group('看板分组', () {
    test('searchPaletteBoards 返回未归档卡片数', () async {
      final boards = await store.searchPaletteBoards('工作');
      expect(boards, hasLength(1));
      expect(boards.single.id, 1);
      // 101/102/104 未归档，103 归档不计。
      expect(boards.single.cardCount, 3);
    });
  });

  group('维护', () {
    test('rebuildSearchIndex 全量重建后仍可检索', () async {
      final count = await store.rebuildSearchIndex();
      // 测试环境（macOS 系统 SQLite / ffi）带 FTS5，5 张卡都应入索引。
      expect(count, 5);
      expect(await idsOf('同步'), {101});
      expect(await idsOf('买菜'), {201});
    });

    test('deleteBoard 清掉该板卡片与索引', () async {
      await store.deleteBoard(2);
      expect(await idsOf('买菜'), isEmpty);
      final boards = await store.searchPaletteBoards('生活');
      expect(boards, isEmpty);
    });

    test('最近记录 LRU 去重置顶并可清空', () async {
      const a = RecentEntry(kind: 'card', id: '1', title: 'A');
      const b = RecentEntry(kind: 'card', id: '2', title: 'B');
      const a2 = RecentEntry(kind: 'card', id: '1', title: 'A2');

      await store.pushRecentPalette(a);
      await store.pushRecentPalette(b);
      await store.pushRecentPalette(a2);

      final recent = await store.readRecentPalette();
      expect(recent.map((e) => e.id), ['1', '2']);
      expect(recent.first.title, 'A2');

      await store.clearRecentPalette();
      expect(await store.readRecentPalette(), isEmpty);
    });
  });
}
