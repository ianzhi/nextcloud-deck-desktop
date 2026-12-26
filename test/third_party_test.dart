// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/third_party.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/pages/third_party_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart'
    show LicenseEntry, LicenseEntryWithLineBreaks;
import 'package:material_ui/material_ui.dart';

LicenseEntry _entry(List<String> packages, String text) => LicenseEntryWithLineBreaks(packages, text);

Widget _wrap(Widget child) {
  return DeckStringsScope(
    strings: DeckStrings.forLocale(const Locale('zh')),
    child: MaterialApp(home: child),
  );
}

void main() {
  // 测试环境里没有 NOTICES，别让它去读 LicenseRegistry（会一直等），直接喂假数据。
  setUp(() => debugLicenseEntries = () => const []);
  tearDown(() => debugLicenseEntries = null);

  test('组件清单里每个包都有协议和仓库地址', () {
    expect(thirdPartyPackages, isNotEmpty);
    for (final pkg in thirdPartyPackages) {
      expect(pkg.name, isNotEmpty);
      expect(pkg.version, isNotEmpty);
      expect(pkg.license, isNotEmpty, reason: '${pkg.name} 缺协议');
      expect(pkg.url, startsWith('http'), reason: '${pkg.name} 缺仓库地址');
    }
  });

  test('只列 pubspec 里直接引用的生产依赖，不含传递依赖和开发依赖', () {
    final names = thirdPartyPackages.map((p) => p.name).toSet();

    // 直接写在 dependencies: 里的都在。
    for (final name in [
      'dio',
      'flutter_riverpod',
      'material_ui',
      'cupertino_ui',
      'shared_preferences',
      'sqflite',
      'tray_manager',
      'window_manager',
      'web_socket_channel',
      'xml',
    ]) {
      expect(names, contains(name), reason: name);
    }

    // 传递依赖不出现：dbus 是 tray_manager 带来的，yaml 只给生成脚本用。
    for (final name in ['dbus', 'yaml', 'flutter_lints', 'sqflite_common']) {
      expect(names, isNot(contains(name)), reason: name);
    }
    // 仓库内的 path 依赖与 sdk 依赖也不算第三方。
    for (final name in ['app_kernel', 'flutter', 'flutter_localizations']) {
      expect(names, isNot(contains(name)), reason: name);
    }

    // 3.50 起 material_ui / cupertino_ui 变成直接依赖；cupertino_icons 因为
    // 全项目零引用已从 dependencies 删掉，所以现在是 18 个。
    expect(thirdPartyPackages.length, 18);
  });

  testWidgets('第三方组件列表显示名字、版本和协议', (tester) async {
    tester.view.physicalSize = const Size(420, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(const ThirdPartyPage()));
    await tester.pump();

    expect(find.text('第三方组件'), findsOneWidget);
    final first = thirdPartyPackages.first;
    expect(find.text(first.name), findsOneWidget);
    expect(find.text('v${first.version}'), findsOneWidget);
    expect(find.text(first.license), findsWidgets);
    expect(find.text('${thirdPartyPackages.length} 个组件'), findsOneWidget);
  });

  testWidgets('组件页有仓库地址；有许可文本时把原文摊出来', (tester) async {
    debugLicenseEntries = () => [
          _entry(['dio'], 'MIT License\n\nPermission is hereby granted, free of charge.'),
        ];

    await tester.pumpWidget(_wrap(const PackageLicensePage(
      package: ThirdPartyPackage(
        name: 'dio',
        version: '5.7.0',
        license: 'MIT',
        url: 'https://github.com/cfug/dio',
      ),
    )));
    await tester.pump();
    await tester.pump();

    expect(find.text('https://github.com/cfug/dio'), findsOneWidget);
    expect(find.textContaining('Permission is hereby granted'), findsOneWidget);
  });

  testWidgets('包没有许可文本时给出说明，而不是一直转圈', (tester) async {
    await tester.pumpWidget(_wrap(const PackageLicensePage(
      package: ThirdPartyPackage(
        name: 'dio',
        version: '5.7.0',
        license: 'MIT',
        url: 'https://github.com/cfug/dio',
      ),
    )));
    await tester.pump();

    expect(find.text('这个组件没有随包附带许可文本。'), findsOneWidget);
  });

  testWidgets('许可协议页先给本应用的 AGPL 全文，再列各包条文', (tester) async {
    debugLicenseEntries = () => [
          _entry(['shared_preferences'], 'BSD 3-Clause text'),
        ];

    await tester.pumpWidget(_wrap(const LicensesPage()));
    await tester.pump();
    await tester.pump();

    // 自己那份 AGPL 不等 NOTICES 就先出来。
    expect(find.text('Deck Desktop · AGPL-3.0'), findsOneWidget);

    // 各包条文排在 AGPL 后面，是懒构建的：滚到底才建出来。
    await tester.scrollUntilVisible(
      find.text('shared_preferences'),
      600,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 200,
    );
    expect(find.text('shared_preferences'), findsOneWidget);
    expect(find.text('BSD 3-Clause text'), findsOneWidget);
  });

  testWidgets('许可协议页不等 NOTICES 就能画出 AGPL 首屏', (tester) async {
    // 条文迟迟不来（真实环境里 NOTICES 要解析一会儿），首屏也不该是空的。
    debugLicenseEntries = () => const [];

    await tester.pumpWidget(_wrap(const LicensesPage()));
    await tester.pump();

    expect(find.text('Deck Desktop · AGPL-3.0'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
