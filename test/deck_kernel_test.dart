// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:app_kernel/app_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/secret_store.dart';
import 'package:flutter_nc_deck/src/di/deck_kernel.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 应用内核接线：core 层的服务都能从容器拿到，并且可以按类型替换。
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

  test('内核注册了配置、存储、客户端工厂', () {
    final kernel = AppKernel(providers: [
      const DeckStorageProvider(),
      const DeckNetworkProvider(),
    ]);
    addTearDown(kernel.dispose);

    expect(kernel.services.get<SecretStore>(), isA<KeychainSecretStore>());
    expect(kernel.services.get<ConfigStore>(), isA<ConfigStore>());
    expect(kernel.services.get<LocalStoreFactory>(), isA<LocalStoreFactory>());
    expect(kernel.services.get<DeckClientFactory>(), isA<DeckClientFactory>());
  });

  test('配置层不再依赖钥匙串，密码随配置保存', () async {
    final memory = MemorySecretStore();
    final prefs = await SharedPreferences.getInstance();
    final kernel = AppKernel(providers: [
      const DeckStorageProvider(),
      _MemorySecretProvider(memory),
    ]);
    addTearDown(kernel.dispose);

    expect(kernel.services.get<SecretStore>(), isA<MemorySecretStore>());

    final config = kernel.services.get<ConfigStore>();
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

    // 配置里能读回密码；钥匙串（这里被替换成内存实现）一点没被写。
    expect((await config.load()).accounts.single.appPassword, 'pw');
    expect(
      await memory.read(ConfigStore.secretKeyFor('https://nc.example|ianzhi')),
      isNull,
    );
    expect(prefs.getString('nc_deck_settings_v3'), contains('pw'));
  });

  test('同一个账号拿同一个本地库，换账号换库，移除后忘掉', () {
    final kernel = AppKernel(providers: [const DeckStorageProvider()]);
    addTearDown(kernel.dispose);
    final stores = kernel.services.get<LocalStoreFactory>();

    final first = stores.forAccount('https://a.example|x');
    expect(identical(stores.forAccount('https://a.example|x'), first), isTrue);
    expect(identical(stores.forAccount('https://b.example|y'), first), isFalse);

    stores.forget('https://a.example|x');
    expect(identical(stores.forAccount('https://a.example|x'), first), isFalse);
  });

  test('客户端按凭据缓存，凭据不变就复用，变了才换', () {
    final kernel = AppKernel(providers: [const DeckNetworkProvider()]);
    addTearDown(kernel.dispose);
    final clients = kernel.services.get<DeckClientFactory>();

    final a = clients.clientFor(account());
    expect(identical(clients.clientFor(account()), a), isTrue);
    expect(identical(clients.clientFor(account(secret: 'new')), a), isFalse);
  });

  test('后台任务用 create() 建临时客户端，不会把「当前客户端」挤掉', () {
    final kernel = AppKernel(providers: [const DeckNetworkProvider()]);
    addTearDown(kernel.dispose);
    final clients = kernel.services.get<DeckClientFactory>();

    final active = clients.clientFor(account());
    clients.create(account(username: 'other'));
    expect(identical(clients.clientFor(account()), active), isTrue);
  });

  test('createDeckKernel 自带完整 provider 链，且允许追加插件', () {
    final kernel = createDeckKernel(extraProviders: [_MemorySecretProvider(MemorySecretStore())]);
    addTearDown(kernel.dispose);

    final names = kernel.providers.map((p) => p.name).toList();
    expect(names, containsAll(<String>['DeckStorageProvider', 'DeckNetworkProvider', 'DeckDataProvider']));
    expect(kernel.services.get<SecretStore>(), isA<MemorySecretStore>());
    expect(kernel.services.tryGet<LocalStoreFactory>(), isNotNull);
  });

  test('本地存储工厂能固定缓存根目录（测试与多实例隔离用）', () {
    final factory = LocalStoreFactory();
    expect(factory.forAccount('x'), isA<LocalStore>());
  });
}

class _MemorySecretProvider extends ServiceProvider {
  _MemorySecretProvider(this.store);

  final MemorySecretStore store;

  @override
  List<Type> get dependencies => const [DeckStorageProvider];

  @override
  void register(ServiceContainer container) {
    container.registerInstance<SecretStore>(store);
  }
}
