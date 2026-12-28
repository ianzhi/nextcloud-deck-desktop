// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/pages/feedback_page.dart';
import 'package:flutter_nc_deck/src/ui/features/account/profile_page.dart';
import 'package:flutter_nc_deck/src/ui/pages/me_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 「我的」是入口列表：每一项点进去是单独一页。
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ProviderContainer> pumpMe(WidgetTester tester) async {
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
    return container;
  }

  testWidgets('「我的」列出同步、外观、语言、关于入口，账号只留顶部卡', (tester) async {
    await pumpMe(tester);

    expect(find.text('账号'), findsNothing);
    // 回收站搬到侧栏了，这里不再重复一份入口。
    expect(find.text('看板回收站'), findsNothing);
    expect(find.text('同步'), findsOneWidget);
    expect(find.text('外观'), findsOneWidget);
    expect(find.text('语言'), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);
  });

  testWidgets('通知属于设置：排在同步之后、外观之前', (tester) async {
    await pumpMe(tester);

    // 通知只改本机的提醒策略，不动服务器数据，所以和外观、语言同属设置组。
    final notif = tester.getTopLeft(find.text('通知')).dy;
    final sync = tester.getTopLeft(find.text('同步')).dy;
    final theme = tester.getTopLeft(find.text('外观')).dy;
    expect(notif, greaterThan(sync));
    expect(notif, lessThan(theme));
  });

  testWidgets('「我的」有反馈入口，点进去是反馈页', (tester) async {
    await pumpMe(tester);

    expect(find.text('反馈与建议'), findsOneWidget);
    await tester.tap(find.text('反馈与建议'));
    await tester.pumpAndSettle();

    expect(find.byType(FeedbackPage), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('顶部账号卡点进去是个人资料页', (tester) async {
    await pumpMe(tester);

    await tester.tap(find.text('未连接'));
    await tester.pumpAndSettle();

    expect(find.byType(ProfilePage), findsOneWidget);
  });

  testWidgets('外观页有主题色，点一个圆点就写进设置', (tester) async {
    final container = await pumpMe(tester);

    await tester.tap(find.text('外观'));
    await tester.pumpAndSettle();

    expect(find.text('主题色'), findsOneWidget);
    // 六个色点都带语义标签，按标签点紫的那一个。
    await tester.tap(find.bySemanticsLabel('紫色'));
    await tester.pumpAndSettle();

    final settings = await container.read(settingsProvider.future);
    expect(settings.accent, DeckAccent.purple);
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
