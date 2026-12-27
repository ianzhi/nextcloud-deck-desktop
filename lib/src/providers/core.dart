// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/migration.dart';
import 'package:flutter_nc_deck/src/core/nextcloud_files.dart';
import 'package:flutter_nc_deck/src/core/schema_migrations.dart';
import 'package:flutter_nc_deck/src/core/secret_store.dart';
import 'package:flutter_nc_deck/src/di/factories.dart';
import 'package:flutter_nc_deck/src/providers/auth.dart';

/// 服务图就是 Riverpod 本身。
///
/// 原来这里还包了一层 `packages/app_kernel` 的服务容器：容器负责 register /
/// boot / dispose，Riverpod 负责状态，两套 DI 各管一半，找「这个对象谁造的、
/// 谁释放的」要在两边来回看。现在容器没了：造对象、缓实例、定生命周期都写在
/// 下面的 provider 里，`main()` 只负责先跑一次 [bootProvider]。
///
/// 想换实现（测试里的内存钥匙串、固定的缓存目录）就 override 对应 provider，
/// 跟自己写一个 provider 覆盖没区别。

/// 钥匙串：只有数据迁移用得到，界面层不碰密码。
final secretStoreProvider =
    Provider<SecretStore>((ref) => KeychainSecretStore());

/// 配置与本地存储：叶子依赖，其余 provider 都踩在它上面。
final configStoreProvider = Provider<ConfigStore>((ref) => ConfigStore());

/// 每个账号一个本地库（缓存 + 离线队列），工厂自己按账号缓存实例。
final localStoreFactoryProvider = Provider<LocalStoreFactory>((ref) {
  final factory = LocalStoreFactory();
  ref.onDispose(factory.forgetAll);
  return factory;
});

/// 按账号池化 HTTP 客户端；provider 释放时把连接全断掉。
final deckClientFactoryProvider = Provider<DeckClientFactory>((ref) {
  final factory = DeckClientFactory();
  ref.onDispose(factory.reset);
  return factory;
});

final filesClientFactoryProvider = Provider<NextcloudFilesFactory>((ref) {
  final factory = NextcloudFilesFactory();
  ref.onDispose(factory.reset);
  return factory;
});

/// 启动期的本地数据迁移：任何 provider 读配置之前必须先等它跑完。
///
/// 以前这是内核的 boot 阶段；现在就是图里的一个 FutureProvider，`main()`
/// 第一件事是 `await container.read(bootProvider.future)`，其余 provider
/// 依赖 [configStoreProvider] 时天然排在它后面（因为只有 main 会先等它）。
final bootProvider = FutureProvider<DataMigrationReport>((ref) async {
  ref.watch(secretStoreProvider);
  // 去沙盒后数据目录变了，先把老账号/老缓存搬过来；必须早于任何
  // SharedPreferences 访问（NSUserDefaults 会缓存）。
  await LegacyDataMigration().run();
  return runDataMigrations(secrets: ref.watch(secretStoreProvider));
});

/// 所有账号 + 当前账号。空列表 = 没登录过。
final settingsProvider = FutureProvider<DeckSettings>(
    (ref) => ref.watch(configStoreProvider).load());

/// 当前账号；切换账号只改这一个状态，下游 client / 看板全部跟着重建。
final activeAccountProvider = Provider<DeckAccount?>(
  (ref) => ref.watch(settingsProvider).valueOrNull?.active,
);

/// 客户端由内核负责缓存：只有地址/账号/密码变了才换实例。
///
/// 换看板、改显示名、写 lastBoardId 都会产生新的 [DeckAccount] 对象；
/// 如果每次都 new 一个客户端，下游的看板流会被整体重建，界面就会闪。
final deckClientProvider = Provider<DeckClient?>((ref) {
  final account = ref.watch(activeAccountProvider);
  if (account == null || !account.hasCredentials) return null;
  final client = ref.watch(deckClientFactoryProvider).clientFor(account);
  // 401 只在这里收口：客户端报告，状态层记账，界面据此提示重新登录。
  // 客户端实例是池化复用的，反过来要在 provider 释放时把回调摘掉，免得一个
  // 已经被丢弃的 ref 收到迟到的 401。
  client.onUnauthorized = () {
    try {
      ref.read(authInvalidAccountProvider.notifier).mark(account.id);
    } catch (_) {
      // provider 已经释放（切账号、退出），这次 401 没人需要知道了。
    }
  };
  ref.onDispose(() => client.onUnauthorized = null);
  // ETag 台账落到本地库（按账号分库），下次启动还能拿它换 304。
  final store = ref.watch(localStoreProvider);
  if (store != null) {
    client.etags.attach(
      load: store.readEtag,
      save: (key, etag) => store.writeEtag(key, etag),
    );
  }
  return client;
});

/// 服务端版本：只在「关于」页用。capabilities 是一次轻量 OCS 请求，
/// 一个会话内缓存住（除非换了账号/地址）。
final serverVersionsProvider = FutureProvider<ServerVersions?>((ref) async {
  final client = ref.watch(deckClientProvider);
  if (client == null) return null;
  return client.fetchServerVersions();
});

/// 网盘（Nextcloud Files）浏览：只用于「从网盘选附件」，读不到就报错给用户看。
final filesBrowserProvider = Provider<NextcloudFiles?>((ref) {
  final account = ref.watch(activeAccountProvider);
  if (account == null || !account.hasCredentials) return null;
  return ref.watch(filesClientFactoryProvider).forAccount(account);
});

/// 当前账号的本地副本（看板缓存 + 离线队列）。切账号自动换目录。
final localStoreProvider = Provider<LocalStore?>((ref) {
  final account = ref.watch(activeAccountProvider);
  if (account == null) return null;
  return ref.watch(localStoreFactoryProvider).forAccount(account.id);
});
