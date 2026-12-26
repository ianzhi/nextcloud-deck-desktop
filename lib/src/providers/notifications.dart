// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/in_app_notice.dart';
import 'package:flutter_nc_deck/src/core/local_reminders.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/reminders.dart';
import 'package:flutter_nc_deck/src/core/unread_comments.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/due_reminder_service.dart';
import 'package:flutter_nc_deck/src/state/in_app_notice_center.dart';
import 'package:flutter_nc_deck/src/state/server_notification_service.dart';

/// 当前账号的本地副本（看板缓存 + 离线队列）。切账号自动换目录。
/// 用户点了到期提醒、还没被界面消费的跳转目标。
final notificationTapProvider =
    StateProvider<NotificationTarget?>((ref) => null);

/// 应用内通知（窗口开着时右上角浮起来的那张小卡）。
final inAppNoticeProvider =
    StateNotifierProvider<InAppNoticeCenter, List<InAppNotice>>(
  (ref) => InAppNoticeCenter(),
);

/// 系统通知调度器。浏览器/Windows 等没有实现的平台是 null。

/// 系统通知调度器。浏览器/Windows 等没有实现的平台是 null。
final reminderSchedulerProvider = Provider<ReminderScheduler?>((ref) {
  final scheduler = createReminderScheduler(
    onTap: (target) =>
        ref.read(notificationTapProvider.notifier).state = target,
  );
  return scheduler;
});

/// 把缓存里有到期日的卡片排成系统通知。
///
/// 触发点很朴素：看板清单变一次（启动、刷新、同步完）就整体重排一次，
/// 新旧提醒全量替换，所以不会出现删了卡片还在响、或者同一张卡排两条。

/// 把缓存里有到期日的卡片排成系统通知。
///
/// 触发点很朴素：看板清单变一次（启动、刷新、同步完）就整体重排一次，
/// 新旧提醒全量替换，所以不会出现删了卡片还在响、或者同一张卡排两条。
final dueReminderServiceProvider = Provider<DueReminderService>((ref) {
  final service = DueReminderService(ref);
  ref.onDispose(service.dispose);
  return service;
});

final serverNotificationServiceProvider =
    Provider<ServerNotificationService>((ref) {
  final service = ServerNotificationService(ref);
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// 「我的一天」的数据：跨看板，所以不能只读当前看板。
///
/// 优先问服务器（每块看板一次详情请求，看板数量本来就不多），失败或没登录
/// 就退回本地缓存——这条视图宁可显示上次的数据，也不要白屏。

/// 有未读评论的卡（按未读条数排序）。和「我的一天」一样读本地缓存，
/// 每块板的详情都要过一遍，所以只在打开「未读评论」时才取。
final unreadCommentsProvider =
    FutureProvider<List<UnreadCommentHit>>((ref) async {
  final store = ref.watch(localStoreProvider);
  if (store == null) return const [];
  final cached = await store.readBoards();
  final boards = <DeckBoard>[];
  for (final entry in cached?.boards ?? const <DeckBoard>[]) {
    if (entry.archived) continue;
    final detail = await store.readBoard(entry.id);
    if (detail != null) boards.add(detail.board);
  }
  return collectUnreadComments(boards);
});

/// 「我的一天」的分组结果。日期从 [now] 算，避免跨零点后分组不刷新。
