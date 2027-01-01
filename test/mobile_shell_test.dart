// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/sidebar.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _account = DeckAccount(
  id: 'https://a.example.com|bob',
  baseUrl: 'https://a.example.com',
  username: 'bob',
  appPassword: '',
);

void main() {
  testWidgets('窄屏没有选看板时也有标题栏和看板抽屉按钮', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = ProviderContainer(overrides: [
      currentBoardIdProvider.overrideWith((ref) => null),
    ]);
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: const Scaffold(body: BoardView()),
      ),
    ));
    await tester.pump();

    expect(find.byType(MobileTitleBar), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);
  });

  testWidgets('账号区点一下弹账号菜单，设置是另一个入口', (tester) async {
    final c = ProviderContainer(overrides: [
      settingsProvider.overrideWith(
        (ref) async => const DeckSettings(
          accounts: [_account],
          activeAccountId: 'https://a.example.com|bob',
        ),
      ),
    ]);
    addTearDown(c.dispose);
    // 侧栏的账号区要读 settingsProvider 才有内容。
    await c.read(settingsProvider.future);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: AccountSwitcher())),
    ));
    await tester.pump();

    // 账号那一行：点开是账号菜单（当前账号带勾、还有添加与删除）。
    await tester.tap(find.text(_account.label));
    await tester.pumpAndSettle();
    // 菜单项是 PopupMenuItem<String> 的私有子类，byType 只认精确类型，
    // 这里用 bySubtype 匹配整族。
    expect(find.bySubtype<PopupMenuItem<String>>(), findsWidgets);
    expect(find.text('添加账号'), findsOneWidget);
    // 删除已改名为「移除账号及数据…」，与「退出但保留本机数据」分开。
    expect(find.textContaining('移除账号及数据'), findsOneWidget);
    // 弹菜单不等于进设置页。
    expect(c.read(panelViewProvider), PanelView.board);

    // 关掉菜单，再点「设置」那一行才切目的地。
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(c.read(panelViewProvider), PanelView.settings);
    expect(c.read(sidebarDrawerProvider), isFalse);
  });
}
