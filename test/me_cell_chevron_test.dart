// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/me_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 「我的」里的箭头只表示"会进下一级"。弹窗类的格子不该有箭头。
void main() {
  Future<void> pumpMe(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({
      'nc_deck_settings_v3': jsonEncode(const DeckSettings(
        accounts: [
          DeckAccount(
            id: 'https://a.example.com|bob',
            baseUrl: 'https://a.example.com',
            username: 'bob',
            appPassword: '',
          ),
        ],
        activeAccountId: 'https://a.example.com|bob',
      ).toJson()),
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: MeView())),
    ));
    await tester.pumpAndSettle();
  }

  /// 找某个格子所在行里有没有箭头。
  Finder chevronIn(WidgetTester tester, String title) => find.descendant(
        of: find.ancestor(
          of: find.text(title),
          matching: find.byType(Row),
        ).first,
        matching: find.byIcon(Icons.chevron_right),
      );

  testWidgets('回收站改成跳页后也带箭头', (tester) async {
    await pumpMe(tester);
    expect(find.text('看板回收站'), findsOneWidget);
    expect(chevronIn(tester, '看板回收站'), findsOneWidget);
  });

  testWidgets('会进下一级的格子仍有箭头', (tester) async {
    await pumpMe(tester);
    for (final title in ['同步', '外观', '语言', '看板回收站', '关于']) {
      expect(find.text(title), findsOneWidget, reason: title);
      expect(chevronIn(tester, title), findsOneWidget, reason: title);
    }
  });

  testWidgets('菜单分两组：同步、外观、语言一组，其余一组', (tester) async {
    await pumpMe(tester);

    double y(String title) => tester.getTopLeft(find.text(title)).dy;

    // 组内顺序：同步 → 外观 → 语言。
    expect(y('同步'), lessThan(y('外观')));
    expect(y('外观'), lessThan(y('语言')));
    // 第二组跟在后面：通知 → 看板回收站 → 反馈 → 赞赏 → 关于。
    expect(y('语言'), lessThan(y('通知')));
    expect(y('通知'), lessThan(y('看板回收站')));
    expect(y('看板回收站'), lessThan(y('关于')));

    // 两组的间距明显大于组内格子的间距。
    final insideGap = y('语言') - y('外观');
    final groupGap = y('通知') - y('语言');
    expect(groupGap, greaterThan(insideGap + 8));
  });
}
