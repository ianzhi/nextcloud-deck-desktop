// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/in_app_notice.dart';

/// 应用内通知的队列：谁都能往里推，界面顶部那叠卡读它。
///
/// 行为按「一眼看见、不挡事」定：
/// - 界面上最多露 [maxVisible] 张，多出来的收进「还有 N 条」里，展开才看得全；
/// - 队列里最多留 [maxKept] 条（更旧的挤掉）；
/// - 每张 [ttl] 之后自己消失；
/// - 同一时刻不会重复推「今天有 N 张到期」这种汇总（[pushDueSummary] 按天去重）。
class InAppNoticeCenter extends StateNotifier<List<InAppNotice>> {
  InAppNoticeCenter() : super(const []);

  /// 右上角一次露几张；超出的折进「还有 N 条」。
  static const int maxVisible = 3;

  /// 队列最多留几条。折叠面板展开时看到的就是这些。
  static const int maxKept = 12;

  static const Duration ttl = Duration(seconds: 6);

  final Map<int, Timer> _timers = {};
  int _seq = 0;
  DateTime? _dueSummaryDay;

  /// 折叠面板展开时按住自动消失，否则用户还没看完就没了。
  bool _hold = false;

  /// 展开/收起折叠面板时调用。
  set hold(bool value) {
    if (_hold == value) return;
    _hold = value;
    if (value || !mounted) return;
    // 松开时重新计时，让展开期间攒下的几条不至于一松手全消失。
    for (final notice in state) {
      _armDismiss(notice.id);
    }
  }

  /// 推一条，返回它的 id。
  int push({
    required String title,
    String body = '',
    InAppNoticeAction action = InAppNoticeAction.none,
    int? boardId,
    int? cardId,
  }) {
    final id = ++_seq;
    final notice = InAppNotice(
      id: id,
      title: title,
      body: body,
      action: action,
      boardId: boardId,
      cardId: cardId,
      at: DateTime.now(),
    );
    var next = [...state, notice];
    if (next.length > maxKept) {
      final dropped = next.first;
      _cancel(dropped.id);
      next = next.sublist(next.length - maxKept);
    }
    state = next;
    _armDismiss(id);
    return id;
  }

  /// 到期汇总：一天只提示一次，别每次同步都来一张。
  ///
  /// [count] 是「今天到期 + 已逾期」的卡数，0 就不提示。
  void pushDueSummary({
    required int count,
    required String title,
    String body = '',
  }) {
    if (count <= 0) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (_dueSummaryDay == today) return;
    _dueSummaryDay = today;
    push(
      title: title,
      body: body,
      action: InAppNoticeAction.myDay,
    );
  }

  void dismiss(int id) {
    _cancel(id);
    if (!mounted) return;
    final next = state.where((n) => n.id != id).toList(growable: false);
    if (next.length == state.length) return;
    state = next;
  }

  void dismissAll() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    if (!mounted) return;
    if (state.isEmpty) return;
    state = const [];
  }

  void _cancel(int id) {
    _timers.remove(id)?.cancel();
  }

  /// 排自动消失；按住时（面板展开）稍后再排一次，不真的消失。
  void _armDismiss(int id) {
    _timers[id]?.cancel();
    _timers[id] = Timer(ttl, () {
      if (!mounted) return;
      if (_hold) {
        _armDismiss(id);
        return;
      }
      dismiss(id);
    });
  }

  @override
  void dispose() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    super.dispose();
  }
}
