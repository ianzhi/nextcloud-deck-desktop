// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:app_kernel/app_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/nextcloud_files.dart';
import 'package:flutter_nc_deck/src/di/deck_kernel.dart';

/// 应用内核：启动时 boot 一次的服务容器。
///
/// `main()` 用 `overrideWithValue` 把已经 boot 过的内核塞进来；只有在没有
/// override 的场景（组件测试、单独起界面）才自己造一个，而且不 boot——
/// 需要数据迁移、钥匙串的场景必须走 `main()`。
final appKernelProvider = Provider<AppKernel>((ref) {
  final kernel = createDeckKernel();
  ref.onDispose(kernel.dispose);
  return kernel;
});

/// 服务容器里那几样东西的**唯一**取用入口。
///
/// 以前每个 provider / action 各自写 `services.get<X>()`，同一份「类型 ↔
/// 用途」的对应关系散在好几处，换实现要挨个去翻。现在词表就这一张：
/// 多一个服务在这里多一个 getter，其余代码只认名字。
extension KernelServices on AppKernel {
  ConfigStore get config => services.get<ConfigStore>();
  DeckClientFactory get deckClients => services.get<DeckClientFactory>();
  NextcloudFilesFactory get filesClients =>
      services.get<NextcloudFilesFactory>();
  LocalStoreFactory get stores => services.get<LocalStoreFactory>();
}

final configStoreProvider =
    Provider<ConfigStore>((ref) => ref.watch(appKernelProvider).config);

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
  final client = ref.watch(appKernelProvider).deckClients.clientFor(account);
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
  return ref.watch(appKernelProvider).filesClients.forAccount(account);
});

/// 当前账号的本地副本（看板缓存 + 离线队列）。切账号自动换目录。
final localStoreProvider = Provider<LocalStore?>((ref) {
  final account = ref.watch(activeAccountProvider);
  if (account == null) return null;
  return ref.watch(appKernelProvider).stores.forAccount(account.id);
});
