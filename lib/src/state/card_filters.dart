// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';

class CardFilters {
  const CardFilters({
    this.labels = const {},
    this.assignees = const {},
    this.due = DueFilter.any,
    this.hideCompleted = false,
    this.unreadOnly = false,
  });

  final Set<int> labels;
  final Set<String> assignees;
  final DueFilter due;
  final bool hideCompleted;
  final bool unreadOnly;

  bool get isEmpty =>
      labels.isEmpty &&
      assignees.isEmpty &&
      due == DueFilter.any &&
      !hideCompleted &&
      !unreadOnly;

  /// 「几项条件」——头部漏斗按钮上的数字。同一组多选只算一项，
  /// 因为徽标要回答的是「我有几处被筛掉了」，不是勾了几个框。
  int get activeCount =>
      (labels.isEmpty ? 0 : 1) +
      (assignees.isEmpty ? 0 : 1) +
      (due == DueFilter.any ? 0 : 1) +
      (hideCompleted ? 1 : 0) +
      (unreadOnly ? 1 : 0);

  CardFilters copyWith({
    Set<int>? labels,
    Set<String>? assignees,
    DueFilter? due,
    bool? hideCompleted,
    bool? unreadOnly,
  }) =>
      CardFilters(
        labels: labels ?? this.labels,
        assignees: assignees ?? this.assignees,
        due: due ?? this.due,
        hideCompleted: hideCompleted ?? this.hideCompleted,
        unreadOnly: unreadOnly ?? this.unreadOnly,
      );

  /// [now] 由调用方传当天的零点，跨零点后重算才不会错。
  /// [unreadCardIds] 只有在开了「只看未读」时才有值，其余时候是空集合。
  /// 卡片是否命中这组条件。
  ///
  /// `now` 不传就按本机今天算：到期类的条件只需要「今天是哪天」，
  /// 让它必填只能在每个调用点重复算一遍日期（测试里还容易漏）。
  bool matches(
    DeckCard card, {
    DateTime? now,
    Set<int> unreadCardIds = const {},
  }) {
    final today = _dayOf(now ?? DateTime.now());
    if (labels.isNotEmpty && !card.labels.any((l) => labels.contains(l.id))) {
      return false;
    }
    if (assignees.isNotEmpty && !card.assignedUsers.any(assignees.contains)) {
      return false;
    }
    if (hideCompleted && card.done != null) return false;
    if (unreadOnly && !unreadCardIds.contains(card.id)) return false;
    switch (due) {
      case DueFilter.any:
        break;
      case DueFilter.none:
        if (card.dueDate != null) return false;
      case DueFilter.overdue:
        final d = card.dueDate;
        if (d == null || !_dayOf(d).isBefore(today)) return false;
      case DueFilter.today:
        final d = card.dueDate;
        if (d == null || _dayOf(d) != today) return false;
      case DueFilter.thisWeek:
        final d = card.dueDate;
        if (d == null) return false;
        final day = _dayOf(d);
        // 「本周内」= 今天到本周末（含今天），逾期的卡不混进来。
        if (day.isBefore(today)) return false;
        if (day.isAfter(today.add(const Duration(days: 7)))) return false;
    }
    return true;
  }

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  /// 包成 `bool Function(DeckCard)`，方便传给 `where` / `buildTimeline(keep:)`。
  bool Function(DeckCard) matcher({
    DateTime? now,
    Set<int> unreadCardIds = const {},
  }) {
    final day = now == null ? _dayOf(DateTime.now()) : _dayOf(now);
    return (card) => matches(card, now: day, unreadCardIds: unreadCardIds);
  }

  CardFilters toggleLabel(int id) => copyWith(
        labels: labels.contains(id)
            ? (Set.of(labels)..remove(id))
            : (Set.of(labels)..add(id)),
      );

  CardFilters toggleAssignee(String uid) => copyWith(
        assignees: assignees.contains(uid)
            ? (Set.of(assignees)..remove(uid))
            : (Set.of(assignees)..add(uid)),
      );
}
