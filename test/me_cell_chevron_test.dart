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

  testWidgets('回收站搬到侧栏后，「我的」里不再有这一格', (tester) async {
    await pumpMe(tester);
    expect(find.text('看板回收站'), findsNothing);
  });

  testWidgets('会进下一级的格子仍有箭头', (tester) async {
    await pumpMe(tester);
    for (final title in ['未读评论', '同步', '外观', '语言', '关于']) {
      expect(find.text(title), findsOneWidget, reason: title);
      expect(chevronIn(tester, title), findsOneWidget, reason: title);
    }
  });

  testWidgets('菜单分三组：通知与同步 / 外观与语言 / 反馈、赞赏与关于', (tester) async {
    await pumpMe(tester);

    double y(String title) => tester.getTopLeft(find.text(title)).dy;

    // 组内顺序。
    expect(y('通知'), lessThan(y('未读评论')));
    expect(y('未读评论'), lessThan(y('同步')));
    expect(y('外观'), lessThan(y('语言')));
    expect(y('反馈与建议'), lessThan(y('请我喝咖啡')));
    expect(y('请我喝咖啡'), lessThan(y('关于')));

    // 组间顺序：第一组整体在第二组上面，第二组在第三组上面。
    expect(y('同步'), lessThan(y('外观')));
    expect(y('语言'), lessThan(y('反馈与建议')));

    // 组间距明显大于组内格子的间距。
    final insideGap = y('未读评论') - y('通知');
    final groupGap = y('外观') - y('同步');
    expect(groupGap, greaterThan(insideGap + 8));
    expect(y('反馈与建议') - y('语言'), greaterThan(insideGap + 8));
  });

  testWidgets('右侧摘要贴着箭头右对齐，不留大段空隙', (tester) async {
    await pumpMe(tester);

    final row = find
        .ancestor(of: find.text('同步'), matching: find.byType(Row))
        .first;
    final chevron = find
        .descendant(of: row, matching: find.byIcon(Icons.chevron_right))
        .first;
    final detail = find
        .descendant(of: row, matching: find.textContaining('还没同步过'))
        .first;

    // 摘要右边缘离箭头左边缘只该差一个 4dp 间距。松约束下这块空隙会大到
    // 半个行宽，文字就直接飘在标题后面，看上去跟左对齐一样。
    final gap = tester.getTopLeft(chevron).dx - tester.getTopRight(detail).dx;
    expect(gap, greaterThanOrEqualTo(0));
    expect(gap, lessThanOrEqualTo(8));
  });
}
