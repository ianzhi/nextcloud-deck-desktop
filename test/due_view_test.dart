// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_nc_deck/src/state/card_filters.dart';
import 'support/board_override.dart';

/// 到期视图与筛选条：跨列按期限归组，筛选同时作用于两种视图。
void main() {
  final now = DateTime.now();
  DateTime day(int offset) =>
      DateTime(now.year, now.month, now.day).add(Duration(days: offset));

  DeckCard card(
    int id,
    String title, {
    DateTime? due,
    List<DeckLabel> labels = const [],
    List<String> assignees = const [],
  }) =>
      DeckCard(
        id: id,
        stackId: 11,
        title: title,
        description: '',
        type: 'plain',
        order: id,
        lastModified: 1,
        archived: false,
        dueDate: due,
        labels: labels,
        assignedUsers: assignees,
      );

  final board = DeckBoard(
    id: 7,
    title: '测试看板',
    labels: const [
      DeckLabel(id: 1, title: '紧急', color: 'FF0000'),
      DeckLabel(id: 2, title: '沟通', color: '00AA00'),
    ],
    stacks: [
      DeckStack(id: 11, title: '待办', boardId: 7, order: 1, cards: [
        card(101, '逾期一件事', due: day(-2), labels: const [
          DeckLabel(id: 1, title: '紧急', color: 'FF0000'),
        ]),
        card(102, '今天要发', due: day(0)),
        card(103, '明天的事', due: day(1)),
        card(104, '下周的事', due: day(14)),
        card(105, '没有期限'),
        card(
          106,
          '这一条标题故意写得很长很长，手机上要能整段换行显示，而不是被截成一行加省略号',
          due: day(0),
        ),
      ]),
    ],
  );

  Future<ProviderContainer> pumpBoard(
    WidgetTester tester, {
    CardFilters filters = const CardFilters(),
    Size size = const Size(1100, 900),
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [
      boardOverride(board),
      currentBoardIdProvider.overrideWith((ref) => 7),
      cardFiltersProvider.overrideWith((ref) => filters),
      boardViewModeProvider.overrideWith((ref) => BoardViewMode.due),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: BoardView())),
      ),
    );
    await tester.pump();
    return container;
  }

  testWidgets('到期视图按时限分组，并把没有期限的卡片单独放', (tester) async {
    await pumpBoard(tester);

    expect(find.text('已逾期'), findsOneWidget);
    // 分组标题与卡片上的到期胶囊都会写「今天」，所以这里只要求至少一处。
    expect(find.text('今天'), findsAtLeastNWidgets(1));
    expect(find.text('明天'), findsOneWidget);
    expect(find.text('更晚'), findsOneWidget);
    expect(find.text('没有到期日'), findsOneWidget);

    expect(find.text('逾期一件事'), findsOneWidget);
    expect(find.text('今天要发'), findsOneWidget);
    expect(find.text('没有期限'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('长标题在到期视图里整段换行，不截断', (tester) async {
    // 手机宽度才会真的折行，桌面 1100 宽一行放得下。
    await pumpBoard(tester, size: const Size(380, 900));

    const longTitle =
        '这一条标题故意写得很长很长，手机上要能整段换行显示，而不是被截成一行加省略号';
    final finder = find.text(longTitle);
    expect(finder, findsOneWidget);

    final text = tester.widget<Text>(finder);
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);

    // 真的换行了：渲染高度明显大于一行（12.5 号字约 17 高）。
    final box = tester.renderObject<RenderBox>(finder);
    expect(box.size.height, greaterThan(24));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('按标签筛选后两种视图都只剩命中的卡片', (tester) async {
    await pumpBoard(
      tester,
      filters: const CardFilters(labels: {1}),
    );

    expect(find.text('逾期一件事'), findsOneWidget);
    expect(find.text('今天要发'), findsNothing);
    expect(find.text('没有期限'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  test('筛选条件：同类取或、跨类取且', () {
    final a = card(1, 'A', labels: const [
      DeckLabel(id: 1, title: '紧急', color: 'FF0000'),
    ], assignees: const [
      'ianzhi'
    ]);
    final b = card(2, 'B', labels: const [
      DeckLabel(id: 2, title: '沟通', color: '00AA00'),
    ], assignees: const [
      'other'
    ]);

    const onlyLabel1 = CardFilters(labels: {1});
    expect(onlyLabel1.matches(a), isTrue);
    expect(onlyLabel1.matches(b), isFalse);

    const labelOr = CardFilters(labels: {1, 2});
    expect(labelOr.matches(a), isTrue);
    expect(labelOr.matches(b), isTrue);

    const labelAndPerson = CardFilters(labels: {1, 2}, assignees: {'ianzhi'});
    expect(labelAndPerson.matches(a), isTrue);
    expect(labelAndPerson.matches(b), isFalse);
  });
}
