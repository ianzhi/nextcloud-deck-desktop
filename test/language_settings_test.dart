import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/secret_store.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/settings_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _account = DeckAccount(
  id: 'https://a.example.com|bob',
  baseUrl: 'https://a.example.com',
  username: 'bob',
  appPassword: '',
);

void main() {
  test('语言偏好能存能读，老配置缺键时跟随系统', () {
    const settings = DeckSettings(
      accounts: [_account],
      activeAccountId: 'https://a.example.com|bob',
      language: DeckLanguage.zh,
    );
    final decoded = DeckSettings.fromJson(
      jsonDecode(jsonEncode(settings.toJson())) as Map<String, dynamic>,
    );
    expect(decoded.language, DeckLanguage.zh);
    expect(decoded.themeMode, DeckThemeMode.system);

    final legacy = DeckSettings.fromJson({
      'accounts': <dynamic>[],
      'themeMode': 'dark',
    });
    expect(legacy.language, DeckLanguage.system);
    expect(legacy.themeMode, DeckThemeMode.dark);
  });

  test('改成中文不会把语言弄丢，也不会把主题弄丢', () {
    const settings = DeckSettings(themeMode: DeckThemeMode.dark);
    final withLanguage = settings.copyWith(language: DeckLanguage.en);
    expect(withLanguage.themeMode, DeckThemeMode.dark);
    expect(withLanguage.language, DeckLanguage.en);
    expect(
      withLanguage.withAccount(_account).language,
      DeckLanguage.en,
    );
    expect(
      withLanguage.withoutAccount(_account.id).language,
      DeckLanguage.en,
    );
  });

  test('读配置（补水钥匙串）后语言偏好还在', () async {
    SharedPreferences.setMockInitialValues({
      'nc_deck_settings_v3': jsonEncode(const DeckSettings(
        accounts: [_account],
        activeAccountId: 'https://a.example.com|bob',
        language: DeckLanguage.zh,
      ).toJson()),
    });
    final store = ConfigStore(secrets: MemorySecretStore());
    final loaded = await store.load();
    expect(loaded.language, DeckLanguage.zh);
  });

  test('localeProvider 跟随设置：en / zh / system', () {
    Future<Locale> localeFor(DeckLanguage language) async {
      final container = ProviderContainer(overrides: [
        settingsProvider.overrideWith((ref) async {
          return DeckSettings(language: language);
        }),
      ]);
      addTearDown(container.dispose);
      // 等设置加载，provider 才会看到偏好。
      await container.read(settingsProvider.future);
      return container.read(localeProvider);
    }

    expect(localeFor(DeckLanguage.en), completion(const Locale('en')));
    expect(localeFor(DeckLanguage.zh), completion(const Locale('zh')));
    // 测试环境的系统语言是 en_US，所以「跟随系统」应该落到英语。
    expect(localeFor(DeckLanguage.system), completion(const Locale('en')));
  });

  testWidgets('设置页点「中文」会把语言存下来', (tester) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(overrides: [
      configStoreProvider.overrideWith(
        (ref) => ConfigStore(secrets: MemorySecretStore()),
      ),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: SettingsView())),
    ));
    await tester.pumpAndSettle();

    expect(find.text('中文'), findsOneWidget);
    await tester.tap(find.text('中文'));
    await tester.pumpAndSettle();

    final language = (await container.read(settingsProvider.future)).language;
    expect(language, DeckLanguage.zh);
  });
}
