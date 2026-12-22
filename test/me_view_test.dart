// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/me_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 「我的」是入口列表：每一项点进去是单独一页。
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pumpMe(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [
      configStoreProvider.overrideWith((ref) => ConfigStore()),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: const Scaffold(body: MeView()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('「我的」列出同步、外观、语言、关于四个入口，账号只留顶部卡', (tester) async {
    await pumpMe(tester);

    expect(find.text('账号'), findsNothing);
    expect(find.text('同步'), findsOneWidget);
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('语言'), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);
  });

  testWidgets('顶部账号卡点进去是账号管理页', (tester) async {
    await pumpMe(tester);

    await tester.tap(find.text('未连接'));
    await tester.pumpAndSettle();

    expect(find.byType(MeAccountsPage), findsOneWidget);
  });

  testWidgets('点「外观」进二级页，三种模式都在', (tester) async {
    await pumpMe(tester);

    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();

    expect(find.byType(MeAppearancePage), findsOneWidget);
    expect(find.text('跟随系统'), findsOneWidget);
    expect(find.text('亮色'), findsOneWidget);
    expect(find.text('暗色'), findsOneWidget);

    // 返回回到列表。
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    expect(find.byType(MeAppearancePage), findsNothing);
    expect(find.text('关于'), findsOneWidget);
  });
}
