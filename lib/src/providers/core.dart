// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:app_kernel/app_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/nextcloud_files.dart';
import 'package:flutter_nc_deck/src/di/deck_kernel.dart';

/// 应用内核：服务容器 + 服务提供者。
///
/// 默认场景（测试、直接起界面）用它自己的内核；`main()` 会先用
/// `overrideWithValue` 换成一个已经 boot 过的内核。
final appKernelProvider = Provider<AppKernel>((ref) {
  final kernel = createDeckKernel();
  ref.onDispose(kernel.dispose);
  return kernel;
});

final configStoreProvider =
    Provider<ConfigStore>((ref) => ref.watch(appKernelProvider).services.get());

/// 所有账号 + 当前账号。空列表 = 没登录过。

/// 所有账号 + 当前账号。空列表 = 没登录过。
final settingsProvider = FutureProvider<DeckSettings>(
    (ref) => ref.watch(configStoreProvider).load());

/// 当前账号；切换账号只改这一个状态，下游 client / 看板全部跟着重建。

/// 当前账号；切换账号只改这一个状态，下游 client / 看板全部跟着重建。
final activeAccountProvider = Provider<DeckAccount?>(
  (ref) => ref.watch(settingsProvider).valueOrNull?.active,
);

/// 客户端由内核负责缓存：只有地址/账号/密码变了才换实例。
///
/// 换看板、改显示名、写 lastBoardId 都会产生新的 [DeckAccount] 对象；
/// 如果每次都 new 一个客户端，下游的看板流会被整体重建，界面就会闪。
/// 服务端版本：只在「关于」页用。capabilities 是一次轻量 OCS 请求，
/// 一个会话内缓存住（除非换了账号/地址）。

/// 客户端由内核负责缓存：只有地址/账号/密码变了才换实例。
///
/// 换看板、改显示名、写 lastBoardId 都会产生新的 [DeckAccount] 对象；
/// 如果每次都 new 一个客户端，下游的看板流会被整体重建，界面就会闪。
/// 服务端版本：只在「关于」页用。capabilities 是一次轻量 OCS 请求，
/// 一个会话内缓存住（除非换了账号/地址）。
final serverVersionsProvider = FutureProvider<ServerVersions?>((ref) async {
  final client = ref.watch(deckClientProvider);
  if (client == null) return null;
  return client.fetchServerVersions();
});

final deckClientProvider = Provider<DeckClient?>((ref) {
  final account = ref.watch(activeAccountProvider);
  if (account == null || !account.hasCredentials) return null;
  final client = ref
      .watch(appKernelProvider)
      .services
      .get<DeckClientFactory>()
      .clientFor(account);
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

/// 网盘（Nextcloud Files）浏览：只用于「从网盘选附件」，读不到就报错给用户看。

/// 网盘（Nextcloud Files）浏览：只用于「从网盘选附件」，读不到就报错给用户看。
final filesBrowserProvider = Provider<NextcloudFiles?>((ref) {
  final account = ref.watch(activeAccountProvider);
  if (account == null || !account.hasCredentials) return null;
  return ref
      .watch(appKernelProvider)
      .services
      .get<NextcloudFilesFactory>()
      .forAccount(account);
});

/// 当前账号的本地副本（看板缓存 + 离线队列）。切账号自动换目录。
/// 用户点了到期提醒、还没被界面消费的跳转目标。

final localStoreProvider = Provider<LocalStore?>((ref) {
  final account = ref.watch(activeAccountProvider);
  if (account == null) return null;
  return ref
      .watch(appKernelProvider)
      .services
      .get<LocalStoreFactory>()
      .forAccount(account.id);
});

/// 同步状态：离线与否、上次同步时间、还有几条写操作没发出去。
