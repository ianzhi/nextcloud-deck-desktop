// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';

/// 「我的一天」里的一条：卡片 + 它所在的看板与列（跳转要用）。
class MyDayItem {
  const MyDayItem({
    required this.board,
    required this.stack,
    required this.card,
  });

  final DeckBoard board;
  final DeckStack stack;
  final DeckCard card;

  DateTime? get due => card.dueDate;
}

/// 「我的一天」的全部内容。
class MyDay {
  const MyDay({
    this.overdue = const [],
    this.today = const [],
    this.assigned = const [],
  });

  /// 已经过了到期日、还没做完的。
  final List<MyDayItem> overdue;

  /// 今天到期的。
  final List<MyDayItem> today;

  /// 指派给我、但没有到期日（或到期日在今天以后）的：今天想先干这些。
  final List<MyDayItem> assigned;

  int get total => overdue.length + today.length + assigned.length;

  /// 侧栏那个角标只算"今天得处理"的：逾期 + 今天。
  int get todayCount => overdue.length + today.length;

  bool get isEmpty => total == 0;
}

/// 把若干看板里"今天该我干的"摊成一组。
///
/// 归入规则（刻意保守，宁少不漏错）：
/// - 看板、列、卡片都不能是归档的，卡片也不能已完成；
/// - 逾期 / 今天：到期日在今天或更早，且**指派给我或没指派**（没指派但今天
///   到期的，也是我今天要处理的）；
/// - 指派给我：指派的人里有我，到期是空的或今天之后的。
///
/// 这样"别人的活"不会混进来——别人指派给别人的卡片即使今天到期也不出现。
MyDay collectMyDay(
  Iterable<DeckBoard> boards, {
  required String uid,
  required DateTime now,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final uidLower = uid.toLowerCase();

  bool mine(DeckCard card) {
    if (uidLower.isEmpty) return false;
    for (final user in card.assignedUsers) {
      if (user.toLowerCase() == uidLower) return true;
    }
    return false;
  }

  bool unassigned(DeckCard card) => card.assignedUsers.isEmpty;

  final overdue = <MyDayItem>[];
  final todayItems = <MyDayItem>[];
  final assigned = <MyDayItem>[];

  for (final board in boards) {
    if (board.archived) continue;
    for (final stack in board.activeStacks) {
      for (final card in stack.activeCards) {
        if (card.isDone) continue;
        final item = MyDayItem(board: board, stack: stack, card: card);
        final due = card.dueDate;
        final day = due == null
            ? null
            : DateTime(due.year, due.month, due.day);

        if (day != null && !day.isAfter(today)) {
          // 今天到期 / 已逾期：指派给我、或者根本没人指派。
          if (mine(card) || unassigned(card)) {
            (day.isBefore(today) ? overdue : todayItems).add(item);
          }
          continue;
        }
        // 有到期日但还在今天之后：只算"指派给我"的那部分。
        if (mine(card)) assigned.add(item);
      }
    }
  }

  int byDue(MyDayItem a, MyDayItem b) {
    final da = a.due;
    final db = b.due;
    if (da == null && db == null) return a.card.order.compareTo(b.card.order);
    if (da == null) return 1;
    if (db == null) return -1;
    final cmp = da.compareTo(db);
    return cmp != 0 ? cmp : a.card.order.compareTo(b.card.order);
  }

  overdue.sort(byDue);
  todayItems.sort(byDue);
  assigned.sort(byDue);
  return MyDay(overdue: overdue, today: todayItems, assigned: assigned);
}
