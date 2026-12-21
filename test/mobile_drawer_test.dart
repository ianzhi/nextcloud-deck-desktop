// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/app_shell.dart';
import 'package:flutter_nc_deck/src/ui/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/sidebar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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
      boardProvider.overrideWith((ref) => Stream.value(_board)),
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
}
