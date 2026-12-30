// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';

/// 一条要排进系统的到期提醒。
///
/// 纯数据，不碰平台通道：怎么收集（[collectDueReminders]）和怎么发出去
/// （[ReminderScheduler] 的实现）是两件事，前者可以单测。
class DueReminder {
  const DueReminder({
    required this.id,
    required this.boardId,
    required this.title,
    required this.body,
    required this.at,
  });

  /// 系统通知 id：直接用卡片 id，服务端全局唯一，重排时同一张卡不会重复提醒。
  final int id;

  /// 卡片所属看板：点通知时要先切过去才能找到这张卡。
  final int boardId;
  final String title;
  final String body;

  /// 触发时刻（本地时区）。已经过去的不会被收集。
  final DateTime at;
}

/// 把看板里所有「有到期日、还没完成」的卡片摊成待排的提醒。
///
/// Deck 的到期日经常只选日期（服务端存成 UTC 零点），直接按零点提醒会在
/// 半夜响，所以只带日期的统一挪到当天早上 [morningHour] 点。
List<DueReminder> collectDueReminders(
  Iterable<DeckBoard> boards, {
  required DateTime now,
  int horizonDays = 30,
  int morningHour = 9,
  String Function(DeckBoard board, DeckStack stack)? bodyOf,
}) {
  final horizon = now.add(Duration(days: horizonDays));
  final byId = <int, DueReminder>{};
  for (final board in boards) {
    if (board.deletedAt != null) continue;
    for (final stack in board.stacks) {
      if (stack.archived) continue;
      for (final card in stack.cards) {
        final due = card.dueDate;
        if (due == null || card.done != null || card.archived) continue;
        final local = due.toLocal();
        final at = (local.hour == 0 && local.minute == 0)
            ? DateTime(local.year, local.month, local.day, morningHour)
            : local;
        if (!at.isAfter(now) || at.isAfter(horizon)) continue;
        byId[card.id] = DueReminder(
          id: card.id,
          boardId: board.id,
          title: card.title,
          body: bodyOf?.call(board, stack) ?? board.title,
          at: at,
        );
      }
    }
  }
  final list = byId.values.toList()..sort((a, b) => a.at.compareTo(b.at));
  return list;
}

/// 平台通知的抽象：桌面和手机上实现不同，测试里直接换成假的。
abstract class ReminderScheduler {
  /// 申请通知权限。用户拒绝时返回 false，调用方据此把开关关掉。
  Future<bool> requestPermission();

  /// 用给定的一批提醒整体替换系统里已排的（先清到期提醒再重排）。
  Future<void> replaceAll(List<DueReminder> reminders);

  /// 清掉所有已排的提醒（退出登录时用）。
  Future<void> cancelAll();

  /// 只清到期提醒的排期，保留番茄钟等其它功能预排的通知。
  ///
  /// 关掉「到期提醒」开关、某次同步没有到期卡时调用；不能用 [cancelAll]，
  /// 否则会把正在运行的番茄钟结束通知一起撤掉。默认实现退化为 [cancelAll]，
  /// 测试替身不区分来源时仍然能编译。
  Future<void> cancelDueReminders() => cancelAll();

  /// 预排一个番茄钟阶段结束通知。[at] 是绝对结束时刻；重复调用以同一个
  /// 固定通知 id 覆盖（暂停改期、跳过、重排都不会堆出多条）。
  Future<void> schedulePomodoroEnd({
    required DateTime at,
    required String title,
    String body = '',
  }) async {}

  /// 撤销番茄钟结束通知（暂停 / 跳过 / 停止时）。
  Future<void> cancelPomodoroEnd() async {}

  /// 立刻弹一条通知（服务端推送的事件走这里，不排期）。
  ///
  /// [id] 由调用方给：同一条服务端通知重复弹时用同一个 id 覆盖，而不是堆
  /// 一屏。带了 [boardId] / [cardId] 的，点开直接进那张卡片。
  Future<void> showNow({
    required int id,
    required String title,
    String body = '',
    int? boardId,
    int? cardId,
  });
}
