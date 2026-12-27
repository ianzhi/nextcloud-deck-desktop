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

/// 按账号缓存客户端：key 是「地址 + 用户名 + 应用密码」。
///
/// 以前这里只留「当前那一个」，多账号切来切去每切一次就重建一次 [Dio]，
/// 连接池和 TLS 会话全丢，切回原来的账号也要重新握手。现在按账号各留一份，
/// 来回切是零成本；只保留最近用过的几份（LRU），避免账号多时无限堆。
class _ClientPool<T> {
  _ClientPool(this._create, {this.capacity = 4});

  final T Function(DeckAccount account) _create;
  final int capacity;
  final Map<String, T> _items = {};

  static String keyOf(DeckAccount account) =>
      '${account.baseUrl}\u0000${account.username}\u0000${account.appPassword}';

  T get(DeckAccount account) {
    final key = keyOf(account);
    final hit = _items.remove(key);
    if (hit != null) {
      // 重新插到队尾：Map 的插入顺序就是 LRU 顺序。
      _items[key] = hit;
      return hit;
    }
    final made = _create(account);
    _items[key] = made;
    while (_items.length > capacity) {
      _dispose(_items.remove(_items.keys.first));
    }
    return made;
  }

  void clear() {
    for (final item in _items.values) {
      _dispose(item);
    }
    _items.clear();
  }

  /// 两个客户端都提供了 close()，但泛型上调不到，这里按类型分派。
  static void _dispose(Object? item) {
    if (item is DeckClient) item.close();
    if (item is NextcloudFiles) item.close();
  }
}

class DeckClientFactory {
  late final _ClientPool<DeckClient> _pool =
      _ClientPool((account) => create(account));

  DeckClient clientFor(DeckAccount account) => _pool.get(account);

  /// 不想占用缓存位置时（比如后台补显示名），用这个临时建一个；
  /// 用完记得 close()，否则那条连接会一直挂在连接池里。
  DeckClient create(DeckAccount account) => DeckClient(
        baseUrl: account.baseUrl,
        username: account.username,
        appPassword: account.appPassword,
      );

  void reset() => _pool.clear();
}

/// 网盘浏览客户端：同样按凭证缓存，理由跟 [DeckClientFactory] 一样——
/// 换看板、改显示名都会产生新的账号对象，不缓存就会每次重建。
class NextcloudFilesFactory {
  late final _ClientPool<NextcloudFiles> _pool = _ClientPool(
    (account) => NextcloudFiles(
      baseUrl: account.baseUrl,
      username: account.username,
      appPassword: account.appPassword,
    ),
  );

  NextcloudFiles forAccount(DeckAccount account) => _pool.get(account);

  void reset() => _pool.clear();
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
