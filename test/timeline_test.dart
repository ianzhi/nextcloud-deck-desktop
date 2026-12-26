// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/timeline.dart';
import 'package:flutter_nc_deck/src/ui/features/board/timeline_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

DeckCard card(int id, {DateTime? due, bool done = false, int order = 0}) =>
    DeckCard(
      id: id,
      stackId: 11,
      title: 'C$id',
      description: '',
      type: 'plain',
      order: order,
      lastModified: 0,
      archived: false,
      done: done ? DateTime(2026, 1, 1) : null,
      dueDate: due,
    );

DeckStack stack(int id, List<DeckCard> cards) => DeckStack(
      id: id,
      title: 'S$id',
      boardId: 1,
      order: id,
      cards: cards,
    );

DeckBoard board(List<DeckStack> stacks) => DeckBoard(
      id: 1,
      title: 'B1',
      color: '0082c9',
      stacks: stacks,
    );

void main() {
  final now = DateTime(2026, 12, 22, 15, 30);

  test('未到期卡片从今天画到到期日', () {
    final layout = buildTimeline(
      board([
        stack(11, [card(1, due: DateTime(2026, 12, 26))])
      ]),
      now: now,
    );

    final bar = layout.lanes.single.bars.single;
    final todayIndex = layout.today;
    expect(bar.overdue, isFalse);
    expect(bar.startDay, todayIndex);
    expect(bar.endDay, todayIndex + 4);
  });

  test('逾期卡片从到期日画到今天，并标 overdue', () {
    final layout = buildTimeline(
      board([
        stack(11, [card(1, due: DateTime(2026, 12, 18))])
      ]),
      now: now,
    );

    final bar = layout.lanes.single.bars.single;
    expect(bar.overdue, isTrue);
    expect(bar.endDay, layout.today);
    expect(bar.startDay, layout.today - 4);
  });

  test('今天到期画成一个格子的短条，不算逾期', () {
    final layout = buildTimeline(
      board([
        stack(11, [card(1, due: DateTime(2026, 12, 22))])
      ]),
      now: now,
    );

    final bar = layout.lanes.single.bars.single;
    expect(bar.overdue, isFalse);
    expect(bar.startDay, layout.today);
    expect(bar.endDay, layout.today);
  });

  test('没有到期日的卡片进 unscheduled，已完成的不进', () {
    final layout = buildTimeline(
      board([
        stack(11, [
          card(1),
          card(2, done: true),
          card(3, due: DateTime(2026, 12, 25)),
        ])
      ]),
      now: now,
    );

    final lane = layout.lanes.single;
    expect(lane.bars.map((b) => b.card.id), [3]);
    expect(lane.unscheduled.map((c) => c.id), [1]);
  });

  test('轴至少覆盖今天前后，且包含最远的到期日', () {
    final layout = buildTimeline(
      board([
        stack(11, [card(1, due: DateTime(2027, 3, 1))])
      ]),
      now: now,
    );

    expect(layout.start.isBefore(now) || layout.start == DateTime(2026, 12, 22),
        isTrue);
    expect(layout.days, greaterThan(30));
    final lastDay = layout.dayAt(layout.days - 1);
    expect(lastDay.isBefore(DateTime(2027, 3, 1)), isFalse);
  });

  test('超长跨度截到上限，仍然从今天前一周开始', () {
    final layout = buildTimeline(
      board([
        stack(11, [card(1, due: DateTime(2030, 1, 1))])
      ]),
      now: now,
      maxDays: 120,
    );

    expect(layout.days, 120);
    expect(layout.start, DateTime(2026, 12, 15));
  });

  test('keep 过滤器生效：被筛掉的卡片不出现在任何泳道', () {
    final layout = buildTimeline(
      board([
        stack(11, [
          card(1, due: DateTime(2026, 12, 24)),
          card(2, due: DateTime(2026, 12, 25)),
        ])
      ]),
      now: now,
      keep: (c) => c.id == 2,
    );

    expect(layout.lanes.single.bars.map((b) => b.card.id), [2]);
  });

  test('全空看板返回空布局，且泳道仍在（用于显示空态）', () {
    final layout = buildTimeline(board([stack(11, const [])]), now: now);
    expect(layout.isEmpty, isTrue);
    expect(layout.days, greaterThan(0));
  });

  testWidgets('手机宽度下能画出条子，没有溢出', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = ProviderContainer();
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: Scaffold(body: TimelineView(board: uiBoard())),
      ),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('C1'), findsOneWidget);
    expect(find.text('C3'), findsOneWidget);
    // 没有到期日的卡片不在轴上，落在下面的「没有到期日」区。
    expect(find.text('C4'), findsOneWidget);
    expect(find.textContaining('没有到期日'), findsOneWidget);
  });

  testWidgets('宽屏也能画，空看板走空态', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = ProviderContainer();
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(home: Scaffold(body: TimelineView(board: uiBoard()))),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('C2'), findsOneWidget);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        home: Scaffold(body: TimelineView(board: board([stack(11, const [])]))),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

// --- 界面 ---

DeckBoard uiBoard() {
  // 相对今天取日期：界面测试不该因为跑在哪天而变。
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return board([
    stack(11, [
      card(1, due: today.subtract(const Duration(days: 4))), // 逾期
      card(2, due: today), // 今天
      card(3, due: today.add(const Duration(days: 12))),
      card(4), // 没有到期日
    ]),
  ]);
}
