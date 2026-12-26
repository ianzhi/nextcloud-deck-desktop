// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 外观偏好要能落盘、能读回来（跟随系统 / 亮色 / 暗色）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('主题偏好默认跟随系统', () {
    const settings = DeckSettings();
    expect(settings.themeMode, DeckThemeMode.system);
  });

  test('主题偏好能存能读', () {
    const settings = DeckSettings(themeMode: DeckThemeMode.light);
    final again = DeckSettings.fromJson(settings.toJson());
    expect(again.themeMode, DeckThemeMode.light);
  });

  test('老配置里没有 themeMode 时按跟随系统处理', () {
    final again = DeckSettings.fromJson({'accounts': [], 'activeAccountId': null});
    expect(again.themeMode, DeckThemeMode.system);
  });

  test('改账号列表不会把主题偏好弄丢', () {
    const account = DeckAccount(
      id: 'https://nc.example|ianzhi',
      baseUrl: 'https://nc.example',
      username: 'ianzhi',
      appPassword: 'secret',
    );
    const settings = DeckSettings(themeMode: DeckThemeMode.dark);
    final withAccount = settings.withAccount(account, activate: true);
    expect(withAccount.themeMode, DeckThemeMode.dark);
    expect(withAccount.withoutAccount(account.id).themeMode, DeckThemeMode.dark);
  });

  test('主题色默认 Deck 蓝，能存能读', () {
    expect(const DeckSettings().accent, DeckAccent.blue);
    const settings = DeckSettings(accent: DeckAccent.purple);
    expect(DeckSettings.fromJson(settings.toJson()).accent, DeckAccent.purple);
    // 老配置没有 accent 字段时退回默认，不报错。
    expect(DeckSettings.fromJson({'accounts': []}).accent, DeckAccent.blue);
  });

  test('六个主题色在亮暗两套底色上各有自己的颜色', () {
    for (final accent in DeckAccent.values) {
      final dark = DeckPalette.accentColor(accent, dark: true);
      final light = DeckPalette.accentColor(accent, dark: false);
      expect(dark, isNot(light), reason: '${accent.id} 亮暗同色');
    }
  });

  test('buildDeckTheme 把主题色写进全局配色', () {
    buildDeckTheme(dark: false, accent: DeckAccent.teal);
    expect(DeckPalette.accentKind, DeckAccent.teal);
    expect(DeckPalette.accent,
        DeckPalette.accentColor(DeckAccent.teal, dark: false));
    // 切回默认，别把静态状态漏给同文件里的其他用例。
    buildDeckTheme(dark: false, accent: DeckAccent.blue);
  });

  // 回归：load() 会把钥匙串里的密码补回账号，曾经在这步重建 DeckSettings
  // 时把 themeMode 丢掉，表现为设置里点外观没反应。
  test('读配置（补水钥匙串）后主题偏好还在', () async {
    SharedPreferences.setMockInitialValues({});
    final store = ConfigStore();
    await store.save(const DeckSettings(themeMode: DeckThemeMode.dark));
    final again = await store.load();
    expect(again.themeMode, DeckThemeMode.dark);
  });
}
