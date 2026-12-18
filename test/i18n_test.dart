// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_en.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/i18n/strings_zh.dart';

void main() {
  group('语言解析', () {
    test('中文（含地区变体）走中文', () {
      expect(DeckStrings.forLocale(const Locale('zh')), isA<ZhStrings>());
      expect(DeckStrings.forLocale(const Locale('zh', 'TW')), isA<ZhStrings>());
      expect(DeckStrings.resolve(const Locale('zh', 'HK')),
          const Locale('zh'));
    });

    test('其它语言一律回退英语', () {
      expect(DeckStrings.forLocale(const Locale('en')), isA<EnStrings>());
      expect(DeckStrings.forLocale(const Locale('ja')), isA<EnStrings>());
      expect(DeckStrings.forLocale(null), isA<EnStrings>());
      expect(DeckStrings.resolve(const Locale('de')), const Locale('en'));
    });
  });

  group('文案内容', () {
    test('中英两套是不同语言', () {
      const en = EnStrings();
      const zh = ZhStrings();
      expect(en.cancel, 'Cancel');
      expect(zh.cancel, '取消');
      expect(en.addCard, 'Add card');
      expect(zh.addCard, '添加卡片');
    });

    test('带参文案能正确代入', () {
      const en = EnStrings();
      const zh = ZhStrings();
      expect(en.columnsAndCards(3, 9), contains('3'));
      expect(en.columnsAndCards(3, 9), contains('9'));
      expect(zh.moveToStack('待办'), contains('待办'));
      expect(en.windowTitle('Sprint', 12), contains('Sprint'));
      expect(en.queueOp('cards', 'POST'), 'Create card');
      expect(zh.queueOp('cards', 'POST'), '新建卡片');
    });
  });

  group('DeckStringsScope', () {
    testWidgets('有 scope 时用 scope 的语言', (tester) async {
      await tester.pumpWidget(const DeckStringsScope(
        strings: EnStrings(),
        child: MaterialApp(home: _Probe()),
      ));
      expect(find.text('Cancel'), findsOneWidget);
    });

    testWidgets('没有 scope 时退回全局句柄', (tester) async {
      DeckStrings.current = const EnStrings();
      addTearDown(() => DeckStrings.current = const ZhStrings());
      await tester.pumpWidget(const MaterialApp(home: _Probe()));
      expect(find.text('Cancel'), findsOneWidget);
    });
  });
}

class _Probe extends StatelessWidget {
  const _Probe();

  @override
  Widget build(BuildContext context) => Text(context.s.cancel);
}
