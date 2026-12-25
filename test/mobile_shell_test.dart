// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/board_view.dart';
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

  testWidgets('账号区不再弹菜单，点一下进「我的」并收起抽屉', (tester) async {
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

    await tester.tap(find.byType(AccountSwitcher));
    await tester.pumpAndSettle();

    // 没有 PopupMenu，直接切到设置目的地。
    expect(find.byType(PopupMenuItem<String>), findsNothing);
    expect(c.read(panelViewProvider), PanelView.settings);
    expect(c.read(sidebarDrawerProvider), isFalse);
  });
}
