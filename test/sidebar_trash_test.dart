// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_nc_deck/src/ui/board_trash_page.dart';
import 'package:flutter_nc_deck/src/ui/sidebar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 回收站入口在侧栏底部：桌面分栏和手机抽屉都用同一条。
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpSidebar(WidgetTester tester, double width) async {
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
  }

  testWidgets('桌面侧栏底部有回收站，点进去是整页', (tester) async {
    await pumpSidebar(tester, 300);

    expect(find.text('看板回收站'), findsOneWidget);
    // 看板区头部的旧图标入口已经去掉，只剩底部这一条。
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);

    await tester.tap(find.text('看板回收站'));
    await tester.pumpAndSettle();

    expect(find.byType(BoardTrashPage), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.byType(BoardTrashPage), findsNothing);
  });

  testWidgets('窄屏抽屉里也有回收站', (tester) async {
    await pumpSidebar(tester, 360);
    expect(find.text('看板回收站'), findsOneWidget);
  });

  testWidgets('回收站排在看板列表下方，不在上面那组入口里', (tester) async {
    await pumpSidebar(tester, 300);

    double y(String t) => tester.getTopLeft(find.text(t)).dy;
    // 上面那组是 我的一天 / 通知，回收站在它们下面。
    expect(y('通知'), lessThan(y('看板回收站')));
  });
}
