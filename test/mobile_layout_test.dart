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
        i < 20 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('390 宽上正文是全宽单列流：列改成顶部 chip，卡片铺满屏宽', (tester) async {
    await pumpBoard(tester, container());

    // 列不再是一排横向滚动的固定宽列，而是一条可点的 chip。
    expect(find.text('待办'), findsWidgets);
    expect(find.byKey(const ValueKey('stack-11')), findsNothing);

    // 卡片贴着屏幕左边（只让出页面与卡片自己的内边距），不是屏宽 86% 的窄列。
    expect(tester.getTopLeft(find.text('A')).dx, lessThan(40));
    // 卡片流本身占满整行宽度：手机上就是一整列，不需要再横向滚到别的列。
    final stream = find.descendant(
      of: find.byType(BoardView),
      matching: find.byType(ListView),
    );
    expect(tester.getSize(stream.first).width, closeTo(390, 1));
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
