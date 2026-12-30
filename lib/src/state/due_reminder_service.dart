// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/reminders.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';

class DueReminderService {
  DueReminderService(this._ref);

  final Ref _ref;
  Timer? _debounce;
  bool _running = false;
  bool _dirty = false;
  bool _askedPermission = false;

  ReminderScheduler? get _scheduler => _ref.read(reminderSchedulerProvider);

  /// 攒一下再排：启动时缓存和网络会连着触发两三次。
  void scheduleSync({Duration delay = const Duration(seconds: 3)}) {
    // 没实现通知的平台（测试、Web、Windows）连定时器都别留。
    if (_scheduler == null) return;
    _debounce?.cancel();
    _debounce = Timer(delay, () => unawaited(sync()));
  }

  Future<void> sync({bool askPermission = false}) async {
    if (_running) {
      _dirty = true;
      return;
    }
    _running = true;
    try {
      await _syncOnce(askPermission: askPermission);
    } catch (_) {
      // 通知只是锦上添花：插件不可用（测试、Web、权限异常）时绝不能让
      // 同步流程跟着挂掉。
    } finally {
      _running = false;
      if (_dirty) {
        _dirty = false;
        unawaited(sync(askPermission: askPermission));
      }
    }
  }

  Future<void> _syncOnce({required bool askPermission}) async {
    final scheduler = _scheduler;
    if (scheduler == null) return;

    final settings = await _ref.read(settingsProvider.future);
    final store = _ref.read(localStoreProvider);
    if (!settings.dueReminders || store == null) {
      await scheduler.cancelDueReminders();
      return;
    }

    // Android 13+ 的通知权限是运行时权限：不主动问，系统会静默把通知丢掉，
    // 用户只会觉得「到期了根本没提醒」。只在第一次排期时问一遍。
    if (!_askedPermission) {
      _askedPermission = true;
      if (!await scheduler.requestPermission()) {
        await scheduler.cancelDueReminders();
        return;
      }
    }

    final boards = <DeckBoard>[];
    final cached = await store.readBoards();
    for (final entry in cached?.boards ?? const <DeckBoard>[]) {
      final board = await store.readBoard(entry.id);
      if (board != null) boards.add(board.board);
    }

    final strings = DeckStrings.current;
    final reminders = collectDueReminders(
      boards,
      now: DateTime.now(),
      bodyOf: (board, stack) =>
          strings.dueReminderBody(board.title, stack.title),
    );
    if (reminders.isEmpty) {
      await scheduler.cancelDueReminders();
      return;
    }
    if (askPermission && !await scheduler.requestPermission()) {
      // 拒绝了就什么都别排，免得每次启动都白跑一趟。
      return;
    }
    await scheduler.replaceAll(reminders);
    DeckLog.instance.info('notify', 'reminders scheduled: ${reminders.length}');
    _pushDueSummary(boards);
  }

  /// 顺手在应用内浮一张「今天有 N 张到期」：系统通知可能被划掉，或者这平台
  /// 弹不出来，进应用时还能被提醒一次（一天只浮一次，见 InAppNoticeCenter）。
  void _pushDueSummary(List<DeckBoard> boards) {
    final now = DateTime.now();
    final endOfDay = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final ids = <int>{};
    for (final board in boards) {
      if (board.deletedAt != null) continue;
      for (final stack in board.stacks) {
        if (stack.archived) continue;
        for (final card in stack.cards) {
          final due = card.dueDate?.toLocal();
          if (due == null || card.done != null || card.archived) continue;
          if (due.isAfter(endOfDay)) continue;
          ids.add(card.id);
        }
      }
    }
    if (ids.isEmpty) return;
    final strings = DeckStrings.current;
    _ref.read(inAppNoticeProvider.notifier).pushDueSummary(
          count: ids.length,
          title: strings.inAppDueTitle(ids.length),
          body: strings.inAppDueBody,
        );
  }

  void dispose() => _debounce?.cancel();
}
