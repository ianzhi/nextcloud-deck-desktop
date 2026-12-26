// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import '../core/timeline.dart';
import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'card_detail.dart';
import 'design/tokens.dart';
import 'theme.dart';
import 'widgets.dart';

/// 时间线（甘特）：一列一条泳道，卡片按到期日画成条。
///
/// Deck 的卡片只有到期日、没有开始日，所以条的长度不是编出来的工期，而是
/// "还有多久到截止"：未到期的条从今天画到到期日，逾期的条从到期日画到今天，
/// 拖了多久一眼看得出来。没到期的日卡片进不了轴，单独列在下面。
class TimelineView extends ConsumerWidget {
  const TimelineView({super.key, required this.board});

  final DeckBoard board;

  static const double _dayWidth = 30;
  static const double _barHeight = 24;
  static const double _laneGap = 10;
  static const double _headerHeight = 40;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(cardFiltersProvider);
    final layout = buildTimeline(
      board,
      now: DateTime.now(),
      keep: filters.matches,
    );

    if (layout.isEmpty) {
      return EmptyHint(
        icon: Icons.timeline_outlined,
        title: context.s.timelineEmpty,
        detail: context.s.viewDue,
      );
    }

    // 泳道内条子互相重叠时要往下一行让：贪心分配，够用且不会漏。
    final rowsPerLane = <int, int>{};
    final placement = <int, List<int>>{};
    for (final lane in layout.lanes) {
      final rowEnds = <int>[];
      final rows = <int>[];
      for (final bar in lane.bars) {
        var row = rowEnds.indexWhere((end) => end < bar.startDay);
        if (row < 0) {
          row = rowEnds.length;
          rowEnds.add(bar.endDay);
        } else {
          rowEnds[row] = bar.endDay;
        }
        rows.add(row);
      }
      rowsPerLane[lane.stack.id] = rowEnds.length;
      placement[lane.stack.id] = rows;
    }

    final width = layout.days * _dayWidth;

    // 上半部分是同一张画布里的日期轴，所以横竖滚动是一起的：手机上时间线
    // 本来就得拖，拆成两个滚动区反而更容易迷路。
    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DayHeader(layout: layout, dayWidth: _dayWidth),
              const SizedBox(height: 4),
              for (final lane in layout.lanes)
                if (lane.bars.isNotEmpty || lane.unscheduled.isNotEmpty)
                  _Lane(
                    board: board,
                    lane: lane,
                    layout: layout,
                    rows: rowsPerLane[lane.stack.id] ?? 1,
                    placement: placement[lane.stack.id] ?? const [],
                    dayWidth: _dayWidth,
                    barHeight: _barHeight,
                  ),
              const SizedBox(height: 6),
              _UnscheduledSection(board: board, layout: layout),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.layout, required this.dayWidth});

  final TimelineLayout layout;
  final double dayWidth;

  @override
  Widget build(BuildContext context) {
    final bool compact = dayWidth < 34;
    return SizedBox(
      height: TimelineView._headerHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < layout.days; i++) _cell(layout.dayAt(i), compact),
        ],
      ),
    );
  }

  Widget _cell(DateTime day, bool compact) {
    final isToday = day.isAtSameMomentAs(layout.dayAt(layout.today));
    final weekend =
        day.weekday == DateTime.saturday || day.weekday == DateTime.sunday;
    // 每月一号标出月份，其余日子只写数字；轴长的时候月份是唯一靠谱的锚点。
    final showMonth = day.day == 1;
    return SizedBox(
      width: dayWidth,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (showMonth)
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _monthLabel(day),
                style: TextStyle(
                  fontSize: DeckType.micro,
                  fontWeight: FontWeight.w700,
                  color: DeckPalette.sub,
                ),
              ),
            )
          else
            const SizedBox(height: 12),
          const SizedBox(height: 2),
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isToday ? DeckPalette.accent : Colors.transparent,
              borderRadius: DeckRadius.xsAll,
            ),
            child: Text(
              '${day.day}',
              style: TextStyle(
                fontSize: compact ? DeckType.micro : DeckType.caption,
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                color: isToday
                    ? Colors.white
                    : (weekend ? DeckPalette.faint : DeckPalette.sub),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _monthLabel(DateTime day) {
  // 只写数字：三份语言文件已经够多了，月份没必要再塞一份翻译。
  return '${day.year % 100}/${day.month}';
}

class _Lane extends StatelessWidget {
  const _Lane({
    required this.board,
    required this.lane,
    required this.layout,
    required this.rows,
    required this.placement,
    required this.dayWidth,
    required this.barHeight,
  });

  final DeckBoard board;
  final TimelineLane lane;
  final TimelineLayout layout;
  final int rows;
  final List<int> placement;
  final double dayWidth;
  final double barHeight;

  @override
  Widget build(BuildContext context) {
    final height = rows * (barHeight + 4) + TimelineView._laneGap;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 11,
                  decoration: BoxDecoration(
                    color: board.uiColor,
                    borderRadius: DeckRadius.xsAll,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  lane.stack.title,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    fontWeight: FontWeight.w700,
                    color: DeckPalette.text,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${lane.bars.length}',
                  style: TextStyle(
                    fontSize: DeckType.micro,
                    color: DeckPalette.faint,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _GridPainter(layout: layout, dayWidth: dayWidth),
                  ),
                ),
                for (var i = 0; i < lane.bars.length; i++)
                  Positioned(
                    left: lane.bars[i].startDay * dayWidth + 1,
                    top: placement[i] * (barHeight + 4) + 2,
                    width: (lane.bars[i].endDay - lane.bars[i].startDay + 1) *
                            dayWidth -
                        2,
                    height: barHeight,
                    child: _Bar(board: board, bar: lane.bars[i]),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.board, required this.bar});

  final DeckBoard board;
  final TimelineBar bar;

  @override
  Widget build(BuildContext context) {
    // 逾期用危险色：这条已经不再是"还剩几天"，而是"欠了几天"。
    final color = bar.overdue ? DeckPalette.danger : DeckPalette.accent;
    return Tooltip(
      message: bar.card.title,
      child: InkWell(
        mouseCursor: DeckCursor.click,
        borderRadius: DeckRadius.xsAll,
        onTap: () => showCardDetail(context, board: board, card: bar.card),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.9),
            borderRadius: DeckRadius.xsAll,
            border: Border.all(color: color, width: 0.5),
          ),
          child: Row(
            children: [
              if (bar.overdue)
                const Padding(
                  padding: EdgeInsets.only(right: 3),
                  child: Icon(Icons.priority_high,
                      size: 11, color: Colors.white),
                ),
              Expanded(
                child: Text(
                  bar.card.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: DeckType.micro,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
              if (bar.card.assignedUsers.isNotEmpty)
                const Padding(
                  padding: EdgeInsets.only(left: 3),
                  child: Icon(Icons.person_outline,
                      size: 10, color: Colors.white70),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnscheduledSection extends StatelessWidget {
  const _UnscheduledSection({required this.board, required this.layout});

  final DeckBoard board;
  final TimelineLayout layout;

  @override
  Widget build(BuildContext context) {
    final cards = <DeckCard>[
      for (final lane in layout.lanes) ...lane.unscheduled,
    ];
    if (cards.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${context.s.timelineUnscheduled} · ${cards.length}',
            style: TextStyle(
              fontSize: DeckType.caption,
              fontWeight: FontWeight.w700,
              color: DeckPalette.faint,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final card in cards)
                InkWell(
                  mouseCursor: DeckCursor.click,
                  borderRadius: DeckRadius.xsAll,
                  onTap: () =>
                      showCardDetail(context, board: board, card: card),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: DeckPalette.surfaceHi,
                      borderRadius: DeckRadius.xsAll,
                    ),
                    child: Text(
                      card.title,
                      style: TextStyle(
                        fontSize: DeckType.micro,
                        color: DeckPalette.sub,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 日期网格：周末淡底 + 今天的竖线。画在泳道底下，条子浮在上面。
class _GridPainter extends CustomPainter {
  _GridPainter({required this.layout, required this.dayWidth});

  final TimelineLayout layout;
  final double dayWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = DeckPalette.border
      ..strokeWidth = 1;
    final weekend = Paint()..color = DeckPalette.border.withValues(alpha: 0.4);

    for (var i = 0; i < layout.days; i++) {
      final x = i * dayWidth;
      final day = layout.dayAt(i);
      if (day.weekday == DateTime.saturday ||
          day.weekday == DateTime.sunday) {
        canvas.drawRect(Rect.fromLTWH(x, 0, dayWidth, size.height), weekend);
      }
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    canvas.drawLine(
        Offset(size.width, 0), Offset(size.width, size.height), line);

    if (layout.today >= 0 && layout.today < layout.days) {
      final x = layout.today * dayWidth + dayWidth / 2;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = DeckPalette.accent
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) =>
      old.layout.today != layout.today ||
      old.layout.days != layout.days ||
      old.dayWidth != dayWidth;
}
