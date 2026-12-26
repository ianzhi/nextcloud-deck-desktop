// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:flutter_nc_deck/src/core/notification_inbox.dart';
import 'package:flutter_nc_deck/src/core/server_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 通知列表的状态。
class NotificationInboxState {
  const NotificationInboxState({
    this.entries = const [],
    this.loading = true,
  });

  final List<InboxEntry> entries;

  /// 从本地读出来之前是 true，界面先给个加载态而不是「没有通知」。
  final bool loading;

  int get unread => unreadCount(entries);

  /// 还等着处理的条数（有动作且没点过）。顶部提示用它。
  int get pending => pendingCount(entries);

  NotificationInboxState copyWith({
    List<InboxEntry>? entries,
    bool? loading,
  }) =>
      NotificationInboxState(
        entries: entries ?? this.entries,
        loading: loading ?? this.loading,
      );
}

/// 通知列表：落盘、合并、已读、删除都在这里。
///
/// 按「服务器 + 账号」分开存，切账号就换成那个账号的列表，不会串。
class NotificationInbox extends StateNotifier<NotificationInboxState> {
  NotificationInbox() : super(const NotificationInboxState());

  String? _key;
  bool _disposed = false;

  static String _storageKey(String accountKey) =>
      'notifications.inbox.$accountKey';

  /// 按当前账号换列表。账号没变就直接返回。
  ///
  /// [accountKey] 由调用方给出（和通知去重账本用同一个键）。
  Future<void> useAccount(String? accountKey) async {
    if (accountKey == _key) return;
    _key = accountKey;
    if (accountKey == null) {
      state = const NotificationInboxState(entries: [], loading: false);
      return;
    }
    state = const NotificationInboxState();
    final prefs = await SharedPreferences.getInstance();
    if (_disposed) return;
    final entries = decodeInbox(prefs.getString(_storageKey(accountKey)));
    state = NotificationInboxState(entries: entries, loading: false);
  }

  /// 拉回来一批通知：并进列表并落盘。
  ///
  /// [markRead] 只在首次同步时为真：那一批是历史通知，不该整列表冒红点。
  Future<void> mergeFeed(
    List<ServerNotification> items, {
    bool markRead = false,
  }) async {
    if (items.isEmpty) return;
    final merged = mergeInbox(state.entries, items, markRead: markRead);
    state = state.copyWith(entries: merged, loading: false);
    await _persist();
  }

  Future<void> markAllRead() async {
    if (state.entries.every((e) => e.read)) return;
    state = state.copyWith(
      entries: [for (final e in state.entries) e.asRead()],
      loading: false,
    );
    await _persist();
  }

  Future<void> markRead(int id) async {
    if (state.entries.every((e) => e.id != id || e.read)) return;
    state = state.copyWith(
      entries: [
        for (final e in state.entries) e.id == id ? e.asRead() : e,
      ],
      loading: false,
    );
    await _persist();
  }

  /// 询问式动作点过了：锁住按钮、顺带算已读，但**不删**这条——用户还能回看。
  Future<void> markHandled(int id) async {
    if (state.entries.every((e) => e.id != id || e.handled)) return;
    final at = DateTime.now();
    state = state.copyWith(
      entries: [
        for (final e in state.entries) e.id == id ? e.asHandled(at) : e,
      ],
      loading: false,
    );
    await _persist();
  }

  Future<void> remove(int id) async {    state = state.copyWith(
      entries: withoutEntry(state.entries, id),
      loading: false,
    );
    await _persist();
  }

  Future<void> clear() async {
    state = const NotificationInboxState(entries: [], loading: false);
    await _persist();
  }

  Future<void> _persist() async {
    final key = _key;
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (state.entries.isEmpty) {
      await prefs.remove(_storageKey(key));
      return;
    }
    await prefs.setString(_storageKey(key), encodeInbox(state.entries));
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

final notificationInboxProvider =
    StateNotifierProvider<NotificationInbox, NotificationInboxState>((ref) {
  return NotificationInbox();
});

/// 没读的条数：侧栏角标只看这个，列表内容变了也不重建角标。
final notificationUnreadProvider = Provider<int>((ref) {
  return ref.watch(
    notificationInboxProvider.select((s) => s.unread),
  );
});
