// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'support/board_override.dart';

/// 窄屏（手机）上的布局契约：列宽跟着屏宽走、卡片详情整页打开。
void main() {
  const board = DeckBoard(
    id: 7,
    title: '移动端看板',
    stacks: [
      DeckStack(id: 11, title: '待办', boardId: 7, order: 1, cards: [
        DeckCard(
          id: 101,
          stackId: 11,
          title: 'A',
          description: '',
          type: 'plain',
          order: 1,
          lastModified: 1,
          archived: false,
        ),
      ]),
    ],
  );

  ProviderContainer container() {
    final c = ProviderContainer(overrides: [
      boardOverride(board),
      currentBoardIdProvider.overrideWith((ref) => 7),
    ]);
    addTearDown(c.dispose);
    return c;
  }

  Future<void> pumpBoard(WidgetTester tester, ProviderContainer c) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: const Scaffold(body: BoardView()),
        ),
      ),
    );
    // 看板状态是异步的：等列真的上屏再断言，不要靠「数帧数」这种脆写法。
    for (var i = 0;
        i < 20 &&
            find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('390 宽的屏上列宽跟着屏宽走，右边留出下一列的边', (tester) async {
    await pumpBoard(tester, container());

    // 屏宽的 86%，上限 320：既读得完一张卡，又露出一点下一列。
    final expected = (390 * 0.86).clamp(252.0, 320.0);
    expect(kanbanColumnWidth(tester.element(find.byType(BoardView))),
        closeTo(expected, 1));
    expect(expected, lessThan(390));

    // 列本身按这个宽度渲染（列带 id key，直接量）。
    final column = tester.getSize(find.byKey(const ValueKey('stack-11')));
    expect(column.width, closeTo(expected, 1));
  });

  testWidgets('窄屏点开卡片是整页，不是弹出框', (tester) async {
    await pumpBoard(tester, container());

    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();

    expect(find.byType(CardDetailPage), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    // 整页详情也有标题栏，标题就是卡片标题。
    expect(find.byType(MobileTitleBar), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(MobileTitleBar),
        matching: find.text('A'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('看板标题栏不再挂「在网页打开」图标，收进右侧菜单', (tester) async {
    await pumpBoard(tester, container());

    // 手机标题栏位置紧张，这个低频动作只留在溢出菜单里。
    expect(find.byIcon(Icons.open_in_new), findsNothing);

    // 列头上也有一个 more_horiz，这里只点标题栏里的那个。
    await tester.tap(find.descendant(
      of: find.byType(MobileTitleBar),
      matching: find.byIcon(Icons.more_horiz),
    ));
    await tester.pumpAndSettle();
    expect(find.text('在网页中打开看板'), findsOneWidget);
  });

  testWidgets('窄屏顶部是标题栏：看板名只出现一次，状态栏 inset 由它承担', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 47 * 1.0);
    addTearDown(tester.view.resetPadding);
    await pumpBoard(tester, container());

    expect(find.byType(MobileTitleBar), findsOneWidget);
    // 之前标题在页面内联头里，现在只由标题栏渲染一次，不会重复。
    expect(find.text('移动端看板'), findsOneWidget);

    final bar = tester.getRect(find.byType(MobileTitleBar));
    expect(bar.top, 0);
    expect(bar.height, greaterThan(52));
  });
}
