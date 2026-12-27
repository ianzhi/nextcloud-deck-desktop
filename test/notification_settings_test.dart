// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/pages/notifications_settings_page.dart';
import 'package:flutter_nc_deck/src/ui/widgets/unread_badge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _account = DeckAccount(
  id: 'https://a.example.com|bob',
  baseUrl: 'https://a.example.com',
  username: 'bob',
  appPassword: '',
);

/// 通知设置：提醒、未读提示样式、图标角标的存取与生效。
void main() {
  test('未读提示样式和图标角标能存能读，老配置取默认值', () {
    const defaults = DeckSettings();
    expect(defaults.badgeStyle, DeckBadgeStyle.number);
    expect(defaults.appIconBadge, isTrue);

    final changed = defaults.copyWith(
      badgeStyle: DeckBadgeStyle.dot,
      appIconBadge: false,
    );
    final restored = DeckSettings.fromJson(
      jsonDecode(jsonEncode(changed.toJson())) as Map<String, dynamic>,
    );
    expect(restored.badgeStyle, DeckBadgeStyle.dot);
    expect(restored.appIconBadge, isFalse);

    // 升级上来的配置里没有这两个键：按默认（数字角标、开着）处理。
    final legacy = DeckSettings.fromJson(const {});
    expect(legacy.badgeStyle, DeckBadgeStyle.number);
    expect(legacy.appIconBadge, isTrue);

    // 未知的样式 id 不能把应用弄崩，退回数字。
    expect(DeckBadgeStyle.fromId('weird'), DeckBadgeStyle.number);
  });

  test('加账号、删账号都不会把通知设置弄丢', () {
    const settings = DeckSettings(
      badgeStyle: DeckBadgeStyle.none,
      appIconBadge: false,
      dueReminders: false,
    );
    final added = settings.withAccount(_account);
    expect(added.badgeStyle, DeckBadgeStyle.none);
    expect(added.appIconBadge, isFalse);
    expect(added.dueReminders, isFalse);

    final removed = added.withoutAccount(_account.id);
    expect(removed.badgeStyle, DeckBadgeStyle.none);
    expect(removed.appIconBadge, isFalse);
  });

  test('设置不相等时 == 能区分出来', () {
    const a = DeckSettings();
    expect(a == a.copyWith(badgeStyle: DeckBadgeStyle.dot), isFalse);
    expect(a == a.copyWith(appIconBadge: false), isFalse);
    expect(
      a.hashCode == a.copyWith(badgeStyle: DeckBadgeStyle.dot).hashCode,
      isFalse,
    );
    expect(a == a.copyWith(), isTrue);
  });

  group('UnreadBadge', () {
    Future<void> pump(
      WidgetTester tester,
      DeckBadgeStyle style,
      int count,
    ) async {
      final container = ProviderContainer(overrides: [
        settingsProvider.overrideWith((ref) async {
          return DeckSettings(badgeStyle: style);
        }),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(body: Center(child: UnreadBadge(count: count))),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('数字样式显示计数，超过 99 变 99+', (tester) async {
      await pump(tester, DeckBadgeStyle.number, 7);
      expect(find.text('7'), findsOneWidget);

      await pump(tester, DeckBadgeStyle.number, 120);
      expect(find.text('99+'), findsOneWidget);
    });

    testWidgets('红点样式只留圆点，不写数字', (tester) async {
      await pump(tester, DeckBadgeStyle.dot, 7);
      expect(find.text('7'), findsNothing);
      final dot = tester.widgetList<Container>(find.byType(Container)).where(
            (c) => c.decoration is BoxDecoration &&
                (c.decoration as BoxDecoration).shape == BoxShape.circle,
          );
      expect(dot, isNotEmpty);
    });

    testWidgets('关掉提示时什么都不显示，没读数为 0 也不显示', (tester) async {
      await pump(tester, DeckBadgeStyle.none, 7);
      expect(find.text('7'), findsNothing);
      expect(find.byType(Container), findsNothing);

      await pump(tester, DeckBadgeStyle.number, 0);
      expect(find.text('0'), findsNothing);
      expect(find.byType(Container), findsNothing);
    });
  });

  testWidgets('通知设置页能改样式和角标，改完存进配置', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [
      configStoreProvider.overrideWith((ref) => ConfigStore()),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: NotificationSettingsPage()),
    ));
    await tester.pumpAndSettle();

    // 三个开关/选择器都在同一页：提醒、服务器通知、未读样式、图标角标。
    expect(find.text('服务器通知'), findsWidgets);
    expect(find.text('红点'), findsOneWidget);

    await tester.tap(find.text('红点'));
    await tester.pumpAndSettle();
    expect(
      (await container.read(settingsProvider.future)).badgeStyle,
      DeckBadgeStyle.dot,
    );

    // 别用 Switch.last 猜顺序：按行标题定位「应用图标角标」那一行的开关。
    final iconBadgeSwitch = find.descendant(
      of: find.ancestor(
        of: find.text('应用图标角标'),
        matching: find.byType(DeckRow),
      ),
      matching: find.byType(Switch),
    );
    await tester.tap(iconBadgeSwitch);
    await tester.pumpAndSettle();
    final after = await container.read(settingsProvider.future);
    expect(after.appIconBadge, isFalse);
  });
}
