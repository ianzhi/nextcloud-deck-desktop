// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/timeline.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/board/board_filters.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 时间线（甘特）：一行一条泳道，卡片按到期日画成条。
///
/// Deck 的卡片只有到期日、没有开始日，所以条的长度不是编出来的工期，而是
/// "还有多久到截止"：未到期的条从今天画到到期日，逾期的条从到期日画到今天，
/// 拖了多久一眼看得出来。没到期日的卡片进不了轴，单独列在下面。
///
/// 桌面端的三个要点，缺一个这页就不好用：
/// 1. 日期轴钉在顶部、泳道名钉在左边——横滚的时候不跟着跑，否则看到一根
///    条却不知道是哪天、哪一列；
/// 2. 轴可以调密度——排期密的时候看全局，稀疏的时候看细节；
/// 3. 随时能回到「今天」，轴长到 180 天时不至于要手动找。
class TimelineView extends ConsumerStatefulWidget {
  const TimelineView({super.key, required this.board});

  final DeckBoard board;

  static const double labelWidth = 168;
  static const double barHeight = 22;
  static const double barGap = 4;
  static const double laneGap = 8;
  static const double monthHeight = 20;
  static const double dayHeaderHeight = 28;
  static const double headerHeight = monthHeight + dayHeaderHeight;

  @override
  ConsumerState<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends ConsumerState<TimelineView> {
  /// 0 紧凑 / 1 标准 / 2 宽松。
  int _density = 1;
  static const List<double> _dayWidths = [14, 30, 48];

  double get _dayWidth => _dayWidths[_density];

  final ScrollController _hBody = ScrollController();
  final ScrollController _hHead = ScrollController();
  final ScrollController _vBody = ScrollController();
  final ScrollController _vLabels = ScrollController();

  /// 联动时防止两个控制器互相回推（A 改 B、B 再改 A）。
  bool _linking = false;

  @override
  void initState() {
    super.initState();
    _bind(_hBody, _hHead);
    _bind(_vBody, _vLabels);
    // 首帧就把今天滚到视野中间：打开时间线不该先看到一片空白。
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToToday());
  }

  @override
  void dispose() {
    _hBody.dispose();
    _hHead.dispose();
    _vBody.dispose();
    _vLabels.dispose();
    super.dispose();
  }

  void _bind(ScrollController from, ScrollController to) {
    from.addListener(() {
      if (_linking || !to.hasClients) return;
      _linking = true;
      final max = to.position.maxScrollExtent;
      final target = from.offset.clamp(0.0, max);
      if ((to.offset - target).abs() > 0.5) to.jumpTo(target);
      _linking = false;
    });
  }

  void _scrollToToday() {
    if (!mounted) return;
    final layout = _layout;
    if (layout == null || !_hBody.hasClients || layout.today < 0) return;
    final viewport = _hBody.position.viewportDimension;
    final target = (layout.today * _dayWidth) - viewport / 2 + _dayWidth / 2;
    _hBody.animateTo(
      target.clamp(
          _hBody.position.minScrollExtent, _hBody.position.maxScrollExtent),
      duration: DeckDuration.normal,
      curve: Curves.easeOut,
    );
  }

  TimelineLayout? _layout;

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(cardFiltersProvider);
    final layout = buildTimeline(
      widget.board,
      now: DateTime.now(),
      keep: filters.matcher(
        unreadCardIds: unreadIdsFor(ref, widget.board, filters),
      ),
    );
    _layout = layout;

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
    final visible = [
      for (final lane in layout.lanes)
        if (lane.bars.isNotEmpty || lane.unscheduled.isNotEmpty) lane,
    ];
    final width = layout.days * _dayWidth;
    // 手机上留 168 给列名会把轴挤没，收窄到 96。
    final labelWidth = isCompactWidth(context) ? 96.0 : TimelineView.labelWidth;

    double laneHeight(TimelineLane lane) {
      final rows = rowsPerLane[lane.stack.id] ?? 1;
      return rows * (TimelineView.barHeight + TimelineView.barGap) +
          TimelineView.laneGap;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Toolbar(
          density: _density,
          onDensity: (value) => setState(() => _density = value),
          onToday: _scrollToToday,
          range: _rangeLabel(layout),
        ),
        const DeckHairline(),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 左列：泳道名。纵向滚动跟右边的条子联动，横向不动。
              SizedBox(
                width: labelWidth,
                child: Column(
                  children: [
                    SizedBox(
                      height: TimelineView.headerHeight,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 6, 6),
                          child: Text(
                            context.s.viewTimeline,
                            style: TextStyle(
                              fontSize: DeckType.caption,
                              fontWeight: FontWeight.w700,
                              color: DeckPalette.sub,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _vLabels,
                        physics: const NeverScrollableScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final lane in visible)
                              SizedBox(
                                height: laneHeight(lane),
                                child:
                                    _LaneLabel(lane: lane, board: widget.board),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(width: 1, color: DeckPalette.border),
              // 右列：钉住的日期轴 + 可横竖滚动的条子。
              Expanded(
                child: Column(
                  children: [
                    SizedBox(
                      height: TimelineView.headerHeight,
                      child: SingleChildScrollView(
                        controller: _hHead,
                        scrollDirection: Axis.horizontal,
                        physics: const NeverScrollableScrollPhysics(),
                        child: SizedBox(
                          width: width,
                          child: _DayHeader(
                            layout: layout,
                            dayWidth: _dayWidth,
                          ),
                        ),
                      ),
                    ),
                    const DeckHairline(),
                    Expanded(
                      child: Scrollbar(
                        controller: _vBody,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _vBody,
                          child: Scrollbar(
                            controller: _hBody,
                            thumbVisibility: true,
                            scrollbarOrientation: ScrollbarOrientation.bottom,
                            child: SingleChildScrollView(
                              controller: _hBody,
                              scrollDirection: Axis.horizontal,
                              padding: const EdgeInsets.only(bottom: 18),
                              child: SizedBox(
                                width: width,
                                child: Column(
                                  children: [
                                    for (final lane in visible)
                                      SizedBox(
                                        height: laneHeight(lane),
                                        child: _LaneBars(
                                          board: widget.board,
                                          lane: lane,
                                          layout: layout,
                                          rows: rowsPerLane[lane.stack.id] ?? 1,
                                          placement: placement[lane.stack.id] ??
                                              const [],
                                          dayWidth: _dayWidth,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // 没排期的卡片贴底铺开：它们不在轴上，跟着横滚会跑丢。
        _UnscheduledSection(board: widget.board, layout: layout),
      ],
    );
  }
}

/// 顶部工具条：轴的范围、密度、回到今天。
/// 轴的范围：「12/19 – 1/8 · 21 天」。只写数字，不新增翻译。
String _rangeLabel(TimelineLayout layout) {
  final start = layout.dayAt(0);
  final end = layout.dayAt(layout.days - 1);
  return '${start.month}/${start.day} – ${end.month}/${end.day} · ${layout.days}';
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.density,
    required this.onDensity,
    required this.onToday,
    required this.range,
  });

  final int density;
  final ValueChanged<int> onDensity;
  final VoidCallback onToday;
  final String range;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: LayoutBuilder(builder: (context, constraints) {
        // 手机上三段密度 + 「今天」已经占满一行，区间文字没有位置。
        final showRange = constraints.maxWidth >= 420;
        return Row(
          children: [
            if (showRange)
              Text(
                range,
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.faint),
              ),
            const Spacer(),
            Tooltip(
              message: context.s.timelineZoom,
              child: Container(
                height: 26,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: DeckPalette.bg,
                  borderRadius: DeckRadius.mdAll,
                  border: Border.all(color: DeckPalette.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 3; i++)
                      MouseRegion(
                        cursor: DeckCursor.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onDensity(i),
                          child: Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color: i == density
                                  ? DeckPalette.accent.withValues(alpha: 0.14)
                                  : Colors.transparent,
                              borderRadius: DeckRadius.smAll,
                            ),
                            child: Text(
                              switch (i) {
                                0 => context.s.timelineZoomCompact,
                                1 => context.s.timelineZoomNormal,
                                _ => context.s.timelineZoomWide,
                              },
                              style: TextStyle(
                                fontSize: DeckType.micro,
                                fontWeight: i == density
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: i == density
                                    ? DeckPalette.accent
                                    : DeckPalette.sub,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            DeckButton(
              label: context.s.timelineToday,
              icon: Icons.today_outlined,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: onToday,
            ),
          ],
        );
      }),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.layout, required this.dayWidth});

  final TimelineLayout layout;
  final double dayWidth;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: TimelineView.monthHeight,
          child: Row(
            children: [
              for (var i = 0; i < layout.days; i++)
                if (layout.dayAt(i).day == 1 || i == 0) _monthChip(i),
              const Spacer(),
            ],
          ),
        ),
        SizedBox(
          height: TimelineView.dayHeaderHeight,
          child: Row(
            children: [
              for (var i = 0; i < layout.days; i++)
                _cell(layout.dayAt(i), dayWidth < 34),
            ],
          ),
        ),
      ],
    );
  }

  /// 月份带：从这一段的 1 号（或轴起点）开始，按天数给宽度，超宽才省略。
  Widget _monthChip(int startIndex) {
    final start = layout.dayAt(startIndex);
    var end = startIndex;
    while (end + 1 < layout.days && layout.dayAt(end + 1).day != 1) {
      end++;
    }
    final days = end - startIndex + 1;
    return Container(
      width: days * dayWidth,
      height: TimelineView.monthHeight,
      padding: const EdgeInsets.only(left: 4),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: DeckPalette.border),
          bottom: BorderSide(color: DeckPalette.border),
        ),
      ),
      child: Text(
        // 只写数字：三份语言文件已经够多了，月份没必要再塞一份翻译。
        '${start.year % 100}/${start.month}',
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: TextStyle(
          fontSize: DeckType.micro,
          fontWeight: FontWeight.w700,
          color: DeckPalette.sub,
        ),
      ),
    );
  }

  Widget _cell(DateTime day, bool compact) {
    final isToday = day.isAtSameMomentAs(layout.dayAt(layout.today));
    final weekend =
        day.weekday == DateTime.saturday || day.weekday == DateTime.sunday;
    // 周一给一条分隔，一周一段比一天一格更像排期表。
    final weekStart = day.weekday == DateTime.monday;
    return Container(
      width: dayWidth,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: weekStart
            ? Border(left: BorderSide(color: DeckPalette.border))
            : null,
      ),
      child: Container(
        width: 20,
        height: 20,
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
    );
  }
}

/// 左边的泳道名：列名 + 条数。纵向跟条子一起滚，横向钉住。
class _LaneLabel extends StatelessWidget {
  const _LaneLabel({required this.lane, required this.board});

  final TimelineLane lane;
  final DeckBoard board;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 6, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 3,
            height: 15,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              color: board.uiColor,
              borderRadius: DeckRadius.xsAll,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lane.stack.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    fontWeight: FontWeight.w700,
                    color: DeckPalette.text,
                    height: 1.25,
                  ),
                ),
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
        ],
      ),
    );
  }
}

class _LaneBars extends StatelessWidget {
  const _LaneBars({
    required this.board,
    required this.lane,
    required this.layout,
    required this.rows,
    required this.placement,
    required this.dayWidth,
  });

  final DeckBoard board;
  final TimelineLane lane;
  final TimelineLayout layout;
  final int rows;
  final List<int> placement;
  final double dayWidth;

  @override
  Widget build(BuildContext context) {
    final height = rows * (TimelineView.barHeight + TimelineView.barGap) +
        TimelineView.laneGap;
    return SizedBox(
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
              top: placement[i] *
                      (TimelineView.barHeight + TimelineView.barGap) +
                  2,
              width:
                  (lane.bars[i].endDay - lane.bars[i].startDay + 1) * dayWidth -
                      2,
              height: TimelineView.barHeight,
              child: _Bar(board: board, bar: lane.bars[i], dayWidth: dayWidth),
            ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.board, required this.bar, required this.dayWidth});

  final DeckBoard board;
  final TimelineBar bar;
  final double dayWidth;

  @override
  Widget build(BuildContext context) {
    // 逾期用危险色：这条已经不再是"还剩几天"，而是"欠了几天"。
    final color = bar.overdue ? DeckPalette.danger : DeckPalette.accent;
    final span = (bar.endDay - bar.startDay + 1) * dayWidth;
    final due = bar.card.dueDate;
    final now = DateTime.now();
    final todayDay = DateTime(now.year, now.month, now.day);
    // 逾期卡是「欠了几天」，其余是「还剩几天」；同一天就是今天。
    final days = due == null
        ? 0
        : DateTime(due.year, due.month, due.day).difference(todayDay).inDays;
    final hint = days == 0
        ? context.s.timelineToday
        : (bar.overdue
            ? context.s.daysOverdue(days.abs())
            : context.s.daysLeft(days));

    return Tooltip(
      message: '${bar.card.title}\n$hint',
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
                  child:
                      Icon(Icons.priority_high, size: 11, color: Colors.white),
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
              // 够宽才写期限：窄轴上塞字只会把标题挤没。
              if (span >= 88) ...[
                const SizedBox(width: 4),
                Text(
                  hint,
                  style: const TextStyle(
                    fontSize: DeckType.micro,
                    color: Colors.white70,
                  ),
                ),
              ],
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
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: DeckPalette.border)),
      ),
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
      if (day.weekday == DateTime.saturday || day.weekday == DateTime.sunday) {
        canvas.drawRect(Rect.fromLTWH(x, 0, dayWidth, size.height), weekend);
      }
      // 一天一根细线太密，紧凑档只画周一与月末。
      final weekStart = day.weekday == DateTime.monday;
      if (weekStart || dayWidth >= 26) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
      }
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
