// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/sidebar.dart';
import 'package:flutter_nc_deck/src/ui/pages/app_shell.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'support/board_override.dart';

const _account = DeckAccount(
  id: 'https://a.example.com|bob',
  baseUrl: 'https://a.example.com',
  username: 'bob',
  appPassword: '',
);

const _board = DeckBoard(id: 7, title: '移动端看板', stacks: []);

/// 手机上侧栏是抽屉：标题栏左上角的按钮能把它唤出来、点遮罩能收回去。
void main() {
  Future<ProviderContainer> pumpShell(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = ProviderContainer(overrides: [
      settingsProvider.overrideWith(
        (ref) async => const DeckSettings(
          accounts: [_account],
          activeAccountId: 'https://a.example.com|bob',
        ),
      ),
      currentBoardIdProvider.overrideWith((ref) => 7),
      boardOverride(_board),
      boardsProvider.overrideWith((ref) => Stream.value(const [_board])),
    ]);
    addTearDown(c.dispose);
    await c.read(settingsProvider.future);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: const Scaffold(body: DeckShell()),
      ),
    ));
    await tester.pumpAndSettle();
    return c;
  }

  testWidgets('点标题栏的菜单按钮唤出侧栏抽屉，点遮罩收回', (tester) async {
    await pumpShell(tester);

    // 抽屉常挂在树里，收起时滑到屏幕左侧外面。
    expect(tester.getTopLeft(find.byType(Sidebar)).dx, lessThan(0));

    await tester.tap(find.descendant(
      of: find.byType(MobileTitleBar),
      matching: find.byIcon(Icons.menu),
    ));
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.byType(Sidebar)).dx, closeTo(0, 0.5));
    // 抽屉里只有看板列表：账号和设置都归「我的」，不在这里重复一份。
    expect(find.byType(AccountSwitcher), findsNothing);

    // 点右侧留出的遮罩区域收回。
    await tester.tapAt(const Offset(380, 400));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(Sidebar)).dx, lessThan(0));
  });

  testWidgets('从「我的一天」点看板能切回看板面板', (tester) async {
    final c = await pumpShell(tester);

    // 抽屉 → 我的一天。
    await tester.tap(find.descendant(
      of: find.byType(MobileTitleBar),
      matching: find.byIcon(Icons.menu),
    ));
    await tester.pumpAndSettle();
    // 抽屉和「我的」页里都有「我的一天」，这里点抽屉那一条。
    await tester.tap(find.descendant(
      of: find.byType(Sidebar),
      matching: find.text('我的一天'),
    ));
    // 这一页会挂着加载态（这里没有真客户端），不能用 pumpAndSettle 等静止。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(c.read(panelViewProvider), PanelView.myDay);

    // 再开抽屉点看板：面板必须跟着回去，否则看起来就是卡死在这一页。
    // 隐藏页的按钮不可点，这里直接把抽屉掀开，验的是「点看板」这一段。
    c.read(sidebarDrawerProvider.notifier).state = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.descendant(
      of: find.byType(Sidebar),
      matching: find.text('移动端看板'),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(c.read(panelViewProvider), PanelView.board);
  });
}
