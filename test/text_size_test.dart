// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/pages/settings_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('文字大小默认跟随系统，写进配置后能读回来', () {
    const settings = DeckSettings();
    expect(settings.textSize, DeckTextSize.system);

    final decoded = DeckSettings.fromJson(
      jsonDecode(
        jsonEncode(settings.copyWith(textSize: DeckTextSize.large).toJson()),
      ) as Map<String, dynamic>,
    );
    expect(decoded.textSize, DeckTextSize.large);
  });

  test('老配置里没有字号键时按跟随系统处理', () {
    final legacy = DeckSettings.fromJson({
      'accounts': <dynamic>[],
      'themeMode': 'dark',
      'language': 'zh',
    });
    expect(legacy.textSize, DeckTextSize.system);
    expect(legacy.themeMode, DeckThemeMode.dark);
  });

  test('各档倍率：跟随系统没有倍率，其余逐档变大', () {
    expect(DeckTextSize.system.factor, isNull);
    final factors = DeckTextSize.values
        .where((s) => s.factor != null)
        .map((s) => s.factor!)
        .toList();
    expect(factors, orderedEquals([...factors]..sort()));
    expect(factors.toSet().length, factors.length);
  });

  testWidgets('字号选择器有五档，点一下回调对应档位', (tester) async {
    DeckTextSize? picked;
    await tester.pumpWidget(MaterialApp(
      home: DeckStringsScope(
        strings: DeckStrings.forLocale(const Locale('zh')),
        child: Scaffold(
          body: TextSizePicker(
            value: DeckTextSize.system,
            onChanged: (size) => picked = size,
          ),
        ),
      ),
    ));

    expect(find.text('A'), findsNWidgets(4));
    await tester.tap(find.text('A').last);
    expect(picked, DeckTextSize.xlarge);
  });
}
