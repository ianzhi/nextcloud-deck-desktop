// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:app_kernel/app_kernel.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/migration.dart';
import 'package:flutter_nc_deck/src/core/nextcloud_files.dart';
import 'package:flutter_nc_deck/src/core/schema_migrations.dart';
import 'package:flutter_nc_deck/src/core/secret_store.dart';

/// 按账号拿 [_clientCache] 化的客户端：只有地址/账号/密码变了才换实例。
///
/// 之前这段缓存放在状态层的模块变量里，换容器/换测试就会互相污染；
/// 放进服务里以后，一个内核一份，边界清楚。
class DeckClientFactory {
  DeckClient? _client;
  String? _key;

  DeckClient clientFor(DeckAccount account) {
    final key =
        '${account.baseUrl}\u0000${account.username}\u0000${account.appPassword}';
    if (_client != null && _key == key) return _client!;
    _key = key;
    _client = create(account);
    return _client!;
  }

  /// 不想占用「当前客户端」位置时（比如后台补显示名），用这个临时建一个。
  DeckClient create(DeckAccount account) => DeckClient(
        baseUrl: account.baseUrl,
        username: account.username,
        appPassword: account.appPassword,
      );

  void reset() {
    _client = null;
    _key = null;
  }
}

/// 网盘浏览客户端：同样按凭证缓存，理由跟 [DeckClientFactory] 一样——
/// 换看板、改显示名都会产生新的账号对象，不缓存就会每次重建。
class NextcloudFilesFactory {
  NextcloudFiles? _files;
  String? _key;

  NextcloudFiles forAccount(DeckAccount account) {
    final key =
        '${account.baseUrl}\u0000${account.username}\u0000${account.appPassword}';
    if (_files != null && _key == key) return _files!;
    _key = key;
    _files = NextcloudFiles(
      baseUrl: account.baseUrl,
      username: account.username,
      appPassword: account.appPassword,
    );
    return _files!;
  }

  void reset() {
    _files = null;
    _key = null;
  }
}

/// 每个账号一个本地库（缓存目录 + 离线队列），同一个账号复用同一个实例。
class LocalStoreFactory {
  LocalStoreFactory({Directory? root}) : _root = root;

  /// 测试里可以固定缓存根目录。
  final Directory? _root;
  final Map<String, LocalStore> _stores = {};

  LocalStore forAccount(String accountId) => _stores.putIfAbsent(
        accountId,
        () => LocalStore(accountId: accountId, root: _root),
      );

  /// 账号被移除后，别让它的库一直挂在内存里。
  void forget(String accountId) => _stores.remove(accountId);
}

/// 配置与本地存储：叶子依赖，其它 provider 都踩在它上面。
class DeckStorageProvider extends ServiceProvider {
  const DeckStorageProvider();

  @override
  void register(ServiceContainer container) {
    container.register<SecretStore>((_) => KeychainSecretStore());
    // 密码随配置保存，所以 ConfigStore 不再依赖 SecretStore；后者只留给
    // 数据迁移把老钥匙串条目搬出来。
    container.register<ConfigStore>((_) => ConfigStore());
    container.register<LocalStoreFactory>((_) => LocalStoreFactory());
  }
}

/// 网络层：客户端按账号现取现用。
class DeckNetworkProvider extends ServiceProvider {
  const DeckNetworkProvider();

  @override
  List<Type> get dependencies => const [DeckStorageProvider];

  @override
  void register(ServiceContainer container) {
    container.register<DeckClientFactory>((_) => DeckClientFactory());
    container.register<NextcloudFilesFactory>((_) => NextcloudFilesFactory());
  }
}

/// 本地数据结构迁移：必须在读配置之前跑完，所以放在内核启动阶段。
///
/// 迁移报告注册进容器，界面层从这里取提示，不再靠 main 里传变量。
class DeckDataProvider extends ServiceProvider {
  const DeckDataProvider();

  @override
  List<Type> get dependencies => const [DeckStorageProvider];

  @override
  void register(ServiceContainer container) {
    container.registerInstance<DataMigrationReport>(const DataMigrationReport(
      from: deckDataVersion,
      to: deckDataVersion,
    ));
  }

  @override
  Future<void> boot(ServiceContainer container) async {
    // 去沙盒后数据目录变了，先把老账号/老缓存搬过来；必须早于任何
    // SharedPreferences 访问（NSUserDefaults 会缓存）。
    await LegacyDataMigration().run();
    final report = await runDataMigrations(
      secrets: container.get<SecretStore>(),
    );
    container.registerInstance<DataMigrationReport>(report);
  }
}

/// 组装这个应用的内核。想换实现（比如测试用的内存钥匙串）就在启动前
/// 用 `services.registerInstance` 覆盖，或者另写一个 provider 追加。
AppKernel createDeckKernel({List<ServiceProvider> extraProviders = const []}) {
  return AppKernel(
    debugName: 'deck',
    providers: [
      const DeckStorageProvider(),
      const DeckNetworkProvider(),
      const DeckDataProvider(),
      ...extraProviders,
    ],
  );
}
