// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';

/// 时间线（甘特）里的一条：卡片 + 它所在的列 + 画在哪儿。
class TimelineBar {
  const TimelineBar({
    required this.board,
    required this.stack,
    required this.card,
    required this.startDay,
    required this.endDay,
    required this.overdue,
  });

  final DeckBoard board;
  final DeckStack stack;
  final DeckCard card;

  /// 相对时间轴起点第几天（含）。
  final int startDay;

  /// 相对时间轴起点第几天（含）。
  final int endDay;

  /// 已经过了到期日。
  final bool overdue;
}

/// 一列的行：列名 + 这一列在时间轴上要画的条。
class TimelineLane {
  const TimelineLane({
    required this.stack,
    required this.bars,
    required this.unscheduled,
  });

  final DeckStack stack;
  final List<TimelineBar> bars;

  /// 没有到期日、排不进时间轴的卡片。
  final List<DeckCard> unscheduled;
}

/// 整张时间线的布局结果。纯数据，方便单测，也不依赖 BuildContext。
class TimelineLayout {
  const TimelineLayout({
    required this.start,
    required this.days,
    required this.lanes,
    required this.today,
  });

  /// 时间轴第一天（本地零点）。
  final DateTime start;

  /// 时间轴长度（天），至少 1。
  final int days;

  final List<TimelineLane> lanes;

  /// 今天在轴上的位置：早于 start 就是负的（轴从明天开始之类）。
  final int today;

  bool get isEmpty => lanes.every((l) => l.bars.isEmpty && l.unscheduled.isEmpty);

  DateTime dayAt(int index) => DateTime(start.year, start.month, start.day)
      .add(Duration(days: index));
}

/// 把看板摊成"每列一行、每个有期限的卡片一条"的时间线。
///
/// Deck 的卡片只有到期日、没有开始日，所以这里的"条"不是虚构的工期：
/// - 逾期卡片：从到期日画到今天（那条线说明它拖了多久）；
/// - 未到期卡片：从今天画到到期日（说明还剩多久）。
/// 两种都指向同一个事实——离这件事的截止还有多远，长度是真的。
/// 没有到期日的卡片单独列在 [TimelineLane.unscheduled]，不硬塞进轴上。
TimelineLayout buildTimeline(
  DeckBoard board, {
  required DateTime now,
  int aheadDays = 21,
  int behindDays = 7,
  int maxDays = 180,
  bool Function(DeckCard card)? keep,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final behind = Duration(days: behindDays);
  final ahead = Duration(days: aheadDays);

  final dated = <({DeckStack stack, DeckCard card, DateTime day})>[];
  final lanes = <TimelineLane>[];

  for (final stack in board.activeStacks) {
    final unscheduled = <DeckCard>[];
    for (final card in stack.activeCards) {
      if (keep != null && !keep(card)) continue;
      final due = card.dueDate;
      if (due == null) {
        if (!card.isDone) unscheduled.add(card);
        continue;
      }
      if (card.isDone) continue;
      dated.add((
        stack: stack,
        card: card,
        day: DateTime(due.year, due.month, due.day),
      ));
    }
    lanes.add(TimelineLane(
      stack: stack,
      bars: const <TimelineBar>[],
      unscheduled: unscheduled,
    ));
  }

  if (dated.isEmpty) {
    return TimelineLayout(
      start: today.subtract(behind),
      days: behindDays + aheadDays,
      lanes: lanes,
      today: behindDays,
    );
  }

  var earliest = dated.first.day;
  var latest = dated.first.day;
  for (final entry in dated) {
    if (entry.day.isBefore(earliest)) earliest = entry.day;
    if (entry.day.isAfter(latest)) latest = entry.day;
  }

  // 轴的范围：把最早/最晚的到期日、以及"今天"都包含进来，再留几天余量，
  // 免得卡片贴着边框。
  var start = earliest.isBefore(today.subtract(behind)) ? earliest : today.subtract(behind);
  var end = latest.isAfter(today.add(ahead)) ? latest : today.add(ahead);

  var days = end.difference(start).inDays + 1;
  if (days > maxDays) {
    // 太长的轴在屏幕上没法看：从今天往前留一周，其余砍到上限。
    start = today.subtract(Duration(days: behindDays));
    end = start.add(Duration(days: maxDays - 1));
    days = maxDays;
  }
  if (days < 1) days = 1;

  int offset(DateTime day) => day.difference(start).inDays;

  final byStack = <int, List<TimelineBar>>{};
  for (final entry in dated) {
    final dueOffset = offset(entry.day);
    final todayOffset = offset(today);
    final overdue = entry.day.isBefore(today);
    var barStart = overdue ? dueOffset : todayOffset;
    var barEnd = overdue ? todayOffset : dueOffset;
    if (barStart > barEnd) {
      final swap = barStart;
      barStart = barEnd;
      barEnd = swap;
    }
    // 全部夹在轴内：轴截断了也得看出"这边还有"。
    if (barStart < 0) barStart = 0;
    if (barEnd > days - 1) barEnd = days - 1;
    if (barEnd < 0 || barStart > days - 1) continue;
    byStack.putIfAbsent(entry.stack.id, () => []).add(TimelineBar(
          board: board,
          stack: entry.stack,
          card: entry.card,
          startDay: barStart,
          endDay: barEnd,
          overdue: overdue,
        ));
  }

  final orderedLanes = [
    for (final lane in lanes)
      TimelineLane(
        stack: lane.stack,
        bars: [...?byStack[lane.stack.id]]..sort((a, b) {
            final cmp = a.startDay.compareTo(b.startDay);
            return cmp != 0 ? cmp : a.card.order.compareTo(b.card.order);
          }),
        unscheduled: lane.unscheduled,
      ),
  ];

  return TimelineLayout(
    start: start,
    days: days,
    lanes: orderedLanes,
    today: offset(today),
  );
}
