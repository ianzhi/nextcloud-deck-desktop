// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/secret_store.dart';
import 'package:flutter_nc_deck/src/di/factories.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 服务接线：谁造对象、谁释放，全是 provider；换实现靠 override。
void main() {
  // ConfigStore 一建就会去拿 SharedPreferences，先给个内存实现。
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  DeckAccount account({String username = 'ianzhi', String secret = 'pw'}) =>
      DeckAccount(
        id: 'https://nc.example|$username',
        baseUrl: 'https://nc.example',
        username: username,
        appPassword: secret,
      );

  test('配置、存储、客户端工厂都由 provider 提供', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(secretStoreProvider), isA<KeychainSecretStore>());
    expect(container.read(configStoreProvider), isA<ConfigStore>());
    expect(
      container.read(localStoreFactoryProvider),
      isA<LocalStoreFactory>(),
    );
    expect(container.read(deckClientFactoryProvider), isA<DeckClientFactory>());
  });

  test('换实现只需要 override 一个 provider', () {
    final memory = MemorySecretStore();
    final container = ProviderContainer(
      overrides: [secretStoreProvider.overrideWithValue(memory)],
    );
    addTearDown(container.dispose);

    expect(container.read(secretStoreProvider), same(memory));
  });

  test('配置层不再依赖钥匙串，密码随配置保存', () async {
    final memory = MemorySecretStore();
    final container = ProviderContainer(
      overrides: [secretStoreProvider.overrideWithValue(memory)],
    );
    addTearDown(container.dispose);

    final config = container.read(configStoreProvider);
    await config.save(const DeckSettings(
      accounts: [
        DeckAccount(
          id: 'https://nc.example|ianzhi',
          baseUrl: 'https://nc.example',
          username: 'ianzhi',
          appPassword: 'pw',
        ),
      ],
      activeAccountId: 'https://nc.example|ianzhi',
    ));

    // 配置里能读回密码；钥匙串（这里是内存实现）一点没被写。
    expect((await config.load()).accounts.single.appPassword, 'pw');
    expect(
      await memory.read(ConfigStore.secretKeyFor('https://nc.example|ianzhi')),
      isNull,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('nc_deck_settings_v3'), contains('pw'));
  });

  test('同一个账号拿同一个本地库，换账号换库，移除后忘掉', () {
    final stores = LocalStoreFactory();

    final first = stores.forAccount('https://a.example|x');
    expect(identical(stores.forAccount('https://a.example|x'), first), isTrue);
    expect(identical(stores.forAccount('https://b.example|y'), first), isFalse);

    stores.forget('https://a.example|x');
    expect(identical(stores.forAccount('https://a.example|x'), first), isFalse);
  });

  test('客户端按凭据缓存，凭据不变就复用，变了才换', () {
    final clients = DeckClientFactory();

    final a = clients.clientFor(account());
    expect(identical(clients.clientFor(account()), a), isTrue);
    expect(identical(clients.clientFor(account(secret: 'new')), a), isFalse);
  });

  test('后台任务用 create() 建临时客户端，不会把「当前客户端」挤掉', () {
    final clients = DeckClientFactory();

    final active = clients.clientFor(account());
    clients.create(account(username: 'other'));
    expect(identical(clients.clientFor(account()), active), isTrue);
  });
}
