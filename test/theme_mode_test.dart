// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_test/flutter_test.dart';

/// 外观偏好要能落盘、能读回来（跟随系统 / 亮色 / 暗色）。
void main() {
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
}
