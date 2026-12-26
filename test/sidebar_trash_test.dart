// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/sidebar.dart';
import 'package:flutter_nc_deck/src/ui/pages/board_trash_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 回收站是侧栏里的一种视图：和「我的一天」「通知」并列，点进去只换右侧内容。
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ProviderContainer> pumpSidebar(
    WidgetTester tester,
    double width,
  ) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = ProviderContainer();
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(home: Scaffold(body: Sidebar(width: width))),
    ));
    await tester.pump();
    return c;
  }

  testWidgets('点回收站切右侧面板，不跳页', (tester) async {
    final c = await pumpSidebar(tester, 300);

    expect(find.text('看板回收站'), findsOneWidget);

    await tester.tap(find.text('看板回收站'));
    await tester.pumpAndSettle();

    // 桌面端不再 push 整页：只把面板切走，侧栏还在原处。
    expect(c.read(panelViewProvider), PanelView.trash);
    expect(c.read(boardTrashMountedProvider), isTrue);
    expect(find.text('看板回收站'), findsOneWidget);
    expect(find.byType(BoardTrashView), findsNothing);
  });

  testWidgets('回收站排在通知下面，和「我的一天」同属上面那组', (tester) async {
    await pumpSidebar(tester, 300);

    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    expect(y('我的一天'), lessThan(y('通知')));
    expect(y('通知'), lessThan(y('看板回收站')));
    // 三条都在看板区标题「看板」之上。
    expect(y('看板回收站'), lessThan(y('看板')));
  });

  testWidgets('窄屏抽屉里也有回收站', (tester) async {
    await pumpSidebar(tester, 360);
    expect(find.text('看板回收站'), findsOneWidget);
  });

  testWidgets('没登录时回收站视图给出提示而不是空白', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = ProviderContainer();
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: BoardTrashView())),
    ));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('连接'), findsWidgets);
  });
}
