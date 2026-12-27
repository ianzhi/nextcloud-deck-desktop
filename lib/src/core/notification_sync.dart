// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/push_socket.dart';
import 'package:flutter_nc_deck/src/core/server_notifications.dart';

/// 推送"该去拉一次"的两种来源：长连接，或到点轮询。
enum NotificationSource { socket, poll }

/// 服务端通知的拉取与分发。
///
/// 职责刻意收得很窄：
/// - 有 `notify_push` 就开一条 WebSocket，收到 `notify_notification` 就拉一次；
/// - 不管有没有长连接，都按 [pollInterval] 轮询一次（WebSocket 掉线、服务器
///   没装 notify_push、或者代理把 WS 掐了的实例，全靠这条兜底）；
/// - 拉回来的通知挑出没见过的，交给 [onNew] 去弹系统通知。
///
/// 首次同步只记下 existed 的 id、不弹：刚装完不该被历史通知刷屏。
class NotificationSync {
  NotificationSync({
    required this.client,
    required this.onNew,
    required this.seenStore,
    this.onFeed,
    this.onSourceChanged,
    this.pollInterval = const Duration(seconds: 90),
  });

  final DeckClient client;

  /// 有新通知时回调（可能是多条，按 id 升序）。
  final void Function(List<ServerNotification> fresh) onNew;

  /// 已读过的通知 id，读写都由调用方持久化（换账号/重启后不重复弹）。
  final NotificationSeenStore seenStore;

  /// 每次拿到完整一屏通知时回调（含首次那批历史通知），用来喂应用内列表。
  ///
  /// `firstSync` 为真表示这是这次启动的第一次拉取，内容都是历史通知。
  final void Function(List<ServerNotification> items, {required bool firstSync})?
      onFeed;

  /// 实时通道状态变化（真连上了 / 断了），界面可以用来显示「实时」。
  final void Function(bool live)? onSourceChanged;

  final Duration pollInterval;

  /// 长连接刚建好时，轮询可以稀疏一点：WS 在兜着。
  static const idlePollInterval = Duration(minutes: 10);

  PushSocket? _socket;
  Timer? _timer;
  String? _etag;
  bool _starting = false;
  bool _polling = false;
  bool _stopped = false;
  bool _seeded = false;

  bool get live => _socket?.connected ?? false;

  Future<void> start() async {
    if (_starting || _stopped) return;
    _starting = true;
    try {
      await _startSocket();
      await poll(source: NotificationSource.poll);
      _scheduleNext();
    } finally {
      _starting = false;
    }
  }

  Future<void> _startSocket() async {
    final endpoints = await client.fetchPushEndpoints();
    if (endpoints == null || _stopped) {
      DeckLog.instance.info('notify', '服务器没有 notify_push，走轮询');
      return;
    }
    final socket = PushSocket(
      websocketUrl: endpoints.websocket,
      tokenProvider: () => client.requestPushToken(endpoints.preAuth),
      onEvent: (_) => unawaited(poll(source: NotificationSource.socket)),
      onStateChanged: (live) {
        onSourceChanged?.call(live);
        // 连上/断开都会影响下一次轮询的间隔，立刻按新节奏重排。
        _scheduleNext(live: live);
        if (live) unawaited(poll(source: NotificationSource.socket));
      },
    );
    _socket = socket;
    await socket.start();
  }

  void _scheduleNext({bool? live}) {
    if (_stopped) return;
    _timer?.cancel();
    final interval = (live ?? this.live) ? idlePollInterval : pollInterval;
    _timer = Timer(interval, () async {
      await poll(source: NotificationSource.poll);
      _scheduleNext();
    });
  }

  /// 拉一次。带 etag，服务器没变就是 304。
  Future<void> poll({NotificationSource source = NotificationSource.poll}) async {
    if (_polling || _stopped) return;
    _polling = true;
    try {
      final feed = await client.fetchNotifications(etag: _etag);
      if (feed.etag != null) _etag = feed.etag;
      if (feed.notModified) return;

      final seen = await seenStore.load();
      final fresh = unseenNotifications(feed.items, seen);
      for (final n in feed.items) {
        seen.add(n.id);
      }
      // 记账必须落盘：通知在服务器上最多留 7 天，不落盘的话每次冷启动
      // 都会把同一批旧通知重新弹一遍。
      await seenStore.save(seen);
      // 第一次拉到的都是历史通知，只记账不打扰。
      final first = !_seeded;
      _seeded = true;
      onFeed?.call(feed.items, firstSync: first);
      if (!first && fresh.isNotEmpty) onNew(fresh);
    } on DeckAuthException {
      // 凭证失效：轮询再多次也只会拿到 401，直接把这条连接停掉。重新登录后
      // 由 ServerNotificationService.restart 重新起一条。
      DeckLog.instance.warn('notify', '通知轮询 401 → 停止长连接');
      await stop();
    } catch (e) {
      // 推送是锦上添花：网络抖动、服务器 500 都不该让应用出错。
      DeckLog.instance.warn('notify', '通知轮询失败：$e');
    } finally {
      _polling = false;
    }
  }

  Future<void> stop() async {
    _stopped = true;
    _timer?.cancel();
    _timer = null;
    onSourceChanged?.call(false);
    await _socket?.dispose();
    _socket = null;
  }
}

/// 记录"哪些通知已经弹过"。
abstract class NotificationSeenStore {
  Future<Set<int>> load();
  Future<void> save(Set<int> ids);
}

/// 内存实现：测试和"没有持久层"的场景用。
class MemorySeenStore implements NotificationSeenStore {
  MemorySeenStore([Set<int>? initial]) : _ids = {...?initial};

  Set<int> _ids;

  @override
  Future<Set<int>> load() async => {..._ids};

  @override
  Future<void> save(Set<int> ids) async => _ids = {...ids};
}
