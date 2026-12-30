// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/saved_view_record.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/card_filters.dart';
import 'package:flutter_nc_deck/src/state/saved_views.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CardFilters 序列化', () {
    test('完整条件往返不丢字段', () {
      const original = CardFilters(
        labels: {1, 3},
        assignees: {'alice', unassignedKey},
        due: DueFilter.thisWeek,
        hideCompleted: true,
        unreadOnly: true,
      );
      final restored = CardFilters.fromJson(original.toJson());
      expect(restored, original);
      expect(restored.labels, {1, 3});
      expect(restored.assignees, {'alice', unassignedKey});
      expect(restored.due, DueFilter.thisWeek);
      expect(restored.hideCompleted, true);
      expect(restored.unreadOnly, true);
    });

    test('空条件往返后仍为空', () {
      final restored = CardFilters.fromJson(const CardFilters().toJson());
      expect(restored, const CardFilters());
      expect(restored.isEmpty, true);
    });

    test('损坏 / 缺字段 / 未知枚举都安全回落', () {
      expect(CardFilters.fromJson({}), const CardFilters());
      expect(
        CardFilters.fromJson({
          'labels': 'not-a-list',
          'assignees': [1, 2],
          'due': 'doesNotExist',
          'hideCompleted': 'yes',
        }),
        const CardFilters(),
      );
      final partial = CardFilters.fromJson({
        'labels': [2, 4],
        'due': 'overdue',
      });
      expect(partial.labels, {2, 4});
      expect(partial.due, DueFilter.overdue);
      expect(partial.assignees, isEmpty);
    });

    test('值相等：集合顺序不同也算同一份条件', () {
      expect(
          const CardFilters(labels: {1, 2}), const CardFilters(labels: {2, 1}));
      expect(
        const CardFilters(due: DueFilter.today),
        isNot(const CardFilters(due: DueFilter.overdue)),
      );
    });
  });

  group('应用视图时净化失效标签', () {
    test('看板上已删除的标签被剔除并计数', () {
      const board = DeckBoard(
        id: 1,
        title: 'b',
        labels: [DeckLabel(id: 1, title: '存在', color: '')],
        stacks: [],
      );
      const filters = CardFilters(labels: {1, 2, 9});
      final (sanitized, dropped) = sanitizeViewFilters(filters, board);
      expect(sanitized.labels, {1});
      expect(dropped, 2);
    });

    test('标签都有效时不改动、计数为 0', () {
      const board = DeckBoard(
        id: 1,
        title: 'b',
        labels: [
          DeckLabel(id: 1, title: 'a', color: ''),
          DeckLabel(id: 2, title: 'b', color: ''),
        ],
        stacks: [],
      );
      const filters = CardFilters(labels: {1, 2});
      final (sanitized, dropped) = sanitizeViewFilters(filters, board);
      expect(sanitized, filters);
      expect(dropped, 0);
    });
  });

  group('SavedViewRecord 解析', () {
    test('坏 JSON 返回 null 而不是抛异常', () {
      final now = DateTime(2026, 1, 1);
      final record = SavedViewRecord(
        id: 1,
        boardId: 7,
        name: '坏视图',
        filterJson: '{not json',
        viewMode: 'due',
        createdAt: now,
        updatedAt: now,
      );
      expect(decodeSavedView(record), isNull);
    });

    test('未知模式回落到列视图', () {
      final now = DateTime(2026, 1, 1);
      final record = SavedViewRecord(
        id: 1,
        boardId: 7,
        name: '新模式',
        filterJson: jsonEncode(const CardFilters().toJson()),
        viewMode: 'futureMode',
        createdAt: now,
        updatedAt: now,
      );
      final def = decodeSavedView(record);
      expect(def, isNotNull);
      expect(def!.mode, BoardViewMode.columns);
    });
  });

  group('saved_views 表', () {
    late Directory dir;
    late LocalStore store;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('deck-saved-views');
      store = LocalStore(accountId: 'acc', root: dir);
    });

    tearDown(() async {
      await store.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    SavedViewRecord draft({
      required int boardId,
      required String name,
      String viewMode = 'columns',
      String filterJson = '{}',
    }) {
      final now = DateTime(2026, 1, 1);
      return SavedViewRecord(
        boardId: boardId,
        name: name,
        filterJson: filterJson,
        viewMode: viewMode,
        createdAt: now,
        updatedAt: now,
      );
    }

    test('新增 / 读取 / 更新 / 删除', () async {
      final id = await store.insertSavedView(draft(
        boardId: 7,
        name: '本周紧急',
        viewMode: 'due',
        filterJson: jsonEncode(const CardFilters(
          due: DueFilter.thisWeek,
          hideCompleted: true,
        ).toJson()),
      ));
      expect(id > 0, true);

      var views = await store.readSavedViews(7);
      expect(views, hasLength(1));
      expect(views.single.name, '本周紧急');
      expect(views.single.viewMode, 'due');

      await store.updateSavedView(id, name: '本周 P0', viewMode: 'timeline');
      views = await store.readSavedViews(7);
      expect(views.single.name, '本周 P0');
      expect(views.single.viewMode, 'timeline');

      await store.deleteSavedView(id);
      expect(await store.readSavedViews(7), isEmpty);
    });

    test('按看板隔离且按排序位、id 排序', () async {
      await store.insertSavedView(draft(boardId: 1, name: 'a'));
      await store.insertSavedView(draft(boardId: 1, name: 'b'));
      await store.insertSavedView(draft(boardId: 2, name: 'other-board'));

      final board1 = await store.readSavedViews(1);
      expect(board1.map((v) => v.name), ['a', 'b']);
      expect(await store.readSavedViews(2), hasLength(1));
    });

    test('删除看板时级联清掉它的视图', () async {
      await store.insertSavedView(draft(boardId: 7, name: 'v1'));
      await store.insertSavedView(draft(boardId: 8, name: 'other'));

      await store.deleteBoard(7);

      expect(await store.readSavedViews(7), isEmpty);
      expect(await store.readSavedViews(8), hasLength(1));
    });

    test('关掉重开数据仍在（真实落盘 / 迁移到 v4）', () async {
      await store.insertSavedView(draft(boardId: 7, name: '持久化'));
      await store.close();

      final reopened = LocalStore(accountId: 'acc', root: dir);
      final views = await reopened.readSavedViews(7);
      expect(views.single.name, '持久化');
      await reopened.close();
    });
  });

  group('激活视图脏判定', () {
    test('应用时干净，改动筛选或模式后变脏，更新快照后恢复', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      const filters = CardFilters(hideCompleted: true);
      const mode = BoardViewMode.due;
      container.read(cardFiltersProvider.notifier).state = filters;
      container.read(boardViewModeProvider.notifier).state = mode;
      container.read(activeSavedViewProvider.notifier).state =
          const ActiveSavedView(
        viewId: 1,
        boardId: 1,
        name: 'v',
        filters: filters,
        mode: mode,
      );

      expect(container.read(savedViewDirtyProvider), false);

      container.read(cardFiltersProvider.notifier).state =
          filters.copyWith(unreadOnly: true);
      expect(container.read(savedViewDirtyProvider), true);

      // 模拟「更新视图」：快照同步为当前条件。
      final current = container.read(cardFiltersProvider);
      container.read(activeSavedViewProvider.notifier).state = ActiveSavedView(
        viewId: 1,
        boardId: 1,
        name: 'v',
        filters: current,
        mode: mode,
      );
      expect(container.read(savedViewDirtyProvider), false);
    });

    test('没有激活视图时永远不脏', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(cardFiltersProvider.notifier).state =
          const CardFilters(hideCompleted: true);
      expect(container.read(savedViewDirtyProvider), false);
    });
  });
}
