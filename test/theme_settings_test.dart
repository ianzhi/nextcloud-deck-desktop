import 'dart:convert';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/pages/settings_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('点「暗色」能切换主题', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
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

    final container = ProviderContainer(overrides: [
      configStoreProvider.overrideWith(
        (ref) => ConfigStore(),
      ),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: SettingsView())),
    ));
    await tester.pumpAndSettle();

    // 主题是一个下拉行：先点开，再从菜单里选「暗色」。
    await tester.tap(find.text('主题'));
    await tester.pumpAndSettle();
    expect(find.text('暗色'), findsOneWidget);
    await tester.tap(find.text('暗色'));
    await tester.pumpAndSettle();

    final mode = (await container.read(settingsProvider.future)).themeMode;
    expect(mode, DeckThemeMode.dark);
  });
}
