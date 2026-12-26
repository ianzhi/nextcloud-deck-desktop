// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/in_app_notice.dart';
import 'package:flutter_nc_deck/src/core/notification_sync.dart';
import 'package:flutter_nc_deck/src/core/reminders.dart';
import 'package:flutter_nc_deck/src/core/server_notifications.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/notification_inbox_state.dart';

/// 已弹过的服务端通知 id：按「服务器 + 账号」分开存，切账号不会互相串。
///
/// 存在 SharedPreferences 里而不是配置里：它是一次性的去重账本，丢了最多
/// 重弹一次，不值得进配置结构、更不该跟着配置一起被导出。
class PrefsSeenStore implements NotificationSeenStore {
  PrefsSeenStore(this.key);

  final String key;

  @override
  Future<Set<int>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(key) ?? const <String>[];
    return {
      for (final item in raw)
        if (int.tryParse(item) != null) int.parse(item),
    };
  }

  @override
  Future<void> save(Set<int> ids) async {
    final prefs = await SharedPreferences.getInstance();
    final sorted = ids.toList()..sort();
    await prefs.setStringList(key, sorted.map((e) => '$e').toList());
  }
}

/// 服务端通知（Nextcloud notifications）→ 系统通知。
///
/// 长连接优先、轮询兜底；开关在「我的 → 外观」里。
class ServerNotificationService {
  ServerNotificationService(this._ref);

  final Ref _ref;
  NotificationSync? _sync;
  String? _key;

  bool get live => _sync?.live ?? false;

  /// 按当前账号重建。重复调用是安全的：配置没变就直接返回。
  Future<void> restart() async {
    final account = _ref.read(activeAccountProvider);
    final settings = await _ref.read(settingsProvider.future);
    final client = _ref.read(deckClientProvider);
    final scheduler = _ref.read(reminderSchedulerProvider);

    // 通知列表按账号存；开关关了只是不同步新的，旧的那份照样能翻。
    final inboxKey =
        account == null ? null : '${account.baseUrl}|${account.username}';
    unawaited(
        _ref.read(notificationInboxProvider.notifier).useAccount(inboxKey));

    final key =
        (account == null || client == null || !settings.serverNotifications)
            ? null
            : inboxKey;
    if (key == _key) return;

    await _sync?.stop();
    _sync = null;
    _key = key;
    if (key == null || scheduler == null) return;

    if (!await scheduler.requestPermission()) {
      // 用户不给通知权限，就别开长连接白耗电。
      return;
    }

    final sync = NotificationSync(
      client: client!,
      seenStore: PrefsSeenStore('notifications.seen.$key'),
      onNew: (fresh) => _dispatch(fresh, scheduler),
      // 列表要的是完整一屏（含历史），系统通知只要新的那些。
      onFeed: (items, {required firstSync}) => unawaited(
        _ref
            .read(notificationInboxProvider.notifier)
            .mergeFeed(items, markRead: firstSync),
      ),
    );
    _sync = sync;
    await sync.start();
  }

  Future<void> _dispatch(
      List<ServerNotification> fresh, ReminderScheduler scheduler) async {
    if (fresh.isEmpty) return;
    DeckLog.instance.info(
        'notify', 'server notification x${fresh.length} → system + in-app');
    final inApp = _ref.read(inAppNoticeProvider.notifier);
    for (final n in fresh) {
      // 卡片链接解析出来才带跳转目标：点开就是那张卡，不用用户自己找。
      final target = cardLinkTarget(n.link);
      await scheduler.showNow(
        // 通知 id 是服务器全局自增的小整数，和到期提醒用的卡片 id 不在一个
        // 量级；取负数再加一层保险，两边永远不会互相覆盖。
        id: -n.id,
        title: notificationTitleOf(n),
        body: notificationBodyOf(n),
        boardId: target?.$1,
        cardId: target?.$2,
      );
    }
    // 应用内也浮一张：系统通知被划掉、或者这个平台上根本弹不出来时，
    // 用户至少还能在窗口里看到一次，并且点一下直接进卡片。
    final strings = DeckStrings.current;
    if (fresh.length == 1) {
      final n = fresh.first;
      final target = cardLinkTarget(n.link);
      inApp.push(
        title: notificationTitleOf(n),
        body: notificationBodyOf(n),
        action: target == null ? InAppNoticeAction.none : InAppNoticeAction.card,
        boardId: target?.$1,
        cardId: target?.$2,
      );
    } else {
      inApp.push(
        title: strings.inAppNoticeMany(fresh.length),
        body: strings.notifications,
        action: InAppNoticeAction.myDay,
      );
    }
  }

  /// 用户手动刷新、或刚切完账号：立刻补拉一次。
  Future<void> refreshNow() async => _sync?.poll();

  Future<void> dispose() async => _sync?.stop();
}
