// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/nextcloud_files.dart';

/// 这层只剩「怎么造对象」，不再管注入。
///
/// 谁拿哪一份、什么时候释放，全交给 Riverpod 的 provider（见
/// `providers/core.dart`）；这里都是纯对象，方便单测里直接 new。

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

  /// 账号被移除后，别让它的库一直挂在内存里：连同那条 SQLite 连接一起放掉。
  void forget(String accountId) {
    final store = _stores.remove(accountId);
    if (store != null) unawaited(store.close());
  }

  /// 只留下一个账号的库，其余关掉。
  ///
  /// 只能在确认那些库里没有在跑的写之后用（删账号、退出应用）。切账号时不要
  /// 调：旧账号可能还有一次 writeBoard / enqueue 没写完，关掉就丢了。
  void keepOnly(String? accountId) {
    final stale = <String>[
      for (final id in _stores.keys)
        if (id != accountId) id,
    ];
    for (final id in stale) {
      forget(id);
    }
  }

  /// 整个工厂关掉时清空（provider 释放时调）。
  void forgetAll() {
    for (final store in _stores.values) {
      unawaited(store.close());
    }
    _stores.clear();
  }
}
