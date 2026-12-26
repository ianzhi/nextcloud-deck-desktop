// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/board/board_filters.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 到期视图：把整块看板的卡片按时限归组，跨列看「现在该干什么」。
///
/// 只做分组不做排序魔法：组内按到期时间升序，同日按卡片顺序。
/// 已完成的卡片留在它原来的组里，但灰掉——突然消失比灰着更让人怀疑数据丢了。
class DueView extends ConsumerWidget {
  const DueView({super.key, required this.board});

  final DeckBoard board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(cardFiltersProvider);
    final unreadIds = unreadIdsFor(ref, board, filters);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final weekEnd = today.add(const Duration(days: 7));

    final groups = <_Bucket, List<_DueItem>>{
      for (final b in _Bucket.values) b: <_DueItem>[],
    };

    for (final stack in board.activeStacks) {
      for (final card in stack.activeCards) {
        if (!filters.matches(card, now: today, unreadCardIds: unreadIds)) {
          continue;
        }
        final due = card.dueDate;
        final bucket = due == null
            ? _Bucket.none
            : _bucketOf(due, today, tomorrow, weekEnd);
        groups[bucket]!.add(_DueItem(card: card, stack: stack));
      }
    }

    var total = 0;
    for (final list in groups.values) {
      list.sort((a, b) {
        final da = a.card.dueDate;
        final db = b.card.dueDate;
        if (da == null && db == null) {
          return a.card.order.compareTo(b.card.order);
        }
        if (da == null) return 1;
        if (db == null) return -1;
        return da.compareTo(db);
      });
      total += list.length;
    }

    if (total == 0) {
      return EmptyHint(
        icon: Icons.event_available_outlined,
        title: context.s.dueEmpty,
      );
    }

    final children = <Widget>[];
    for (final bucket in _Bucket.values) {
      final items = groups[bucket]!;
      if (items.isEmpty) continue;
      children.add(_GroupHeader(
        title: bucket.title(context),
        count: items.length,
        danger: bucket == _Bucket.overdue,
      ));
      for (final item in items) {
        children.add(_DueRow(board: board, item: item));
      }
      children.add(const SizedBox(height: DeckSpace.xl));
    }

    return DeckPageWidth(
      child: ListView(
        padding: DeckSpace.listPage,
        children: children,
      ),
    );
  }
}

enum _Bucket { overdue, today, tomorrow, thisWeek, later, none }

_Bucket _bucketOf(
  DateTime due,
  DateTime today,
  DateTime tomorrow,
  DateTime weekEnd,
) {
  final day = DateTime(due.year, due.month, due.day);
  if (day.isBefore(today)) return _Bucket.overdue;
  if (day == today) return _Bucket.today;
  if (day == tomorrow) return _Bucket.tomorrow;
  if (day.isBefore(weekEnd)) return _Bucket.thisWeek;
  return _Bucket.later;
}

extension on _Bucket {
  String title(BuildContext context) {
    final s = context.s;
    switch (this) {
      case _Bucket.overdue:
        return s.dueOverdue;
      case _Bucket.today:
        return s.dueToday;
      case _Bucket.tomorrow:
        return s.dueTomorrow;
      case _Bucket.thisWeek:
        return s.dueThisWeek;
      case _Bucket.later:
        return s.dueLater;
      case _Bucket.none:
        return s.dueNoDate;
    }
  }
}

class _DueItem {
  const _DueItem({required this.card, required this.stack});

  final DeckCard card;
  final DeckStack stack;
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.title,
    required this.count,
    required this.danger,
  });

  final String title;
  final int count;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? DeckPalette.danger : DeckPalette.sub;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxs, DeckSpace.xs, DeckSpace.xxs, DeckSpace.sm),
      child: Row(
        children: [
          Text(
            title,
            style: DeckText.caption(color: color, weight: FontWeight.w700),
          ),
          const SizedBox(width: DeckSpace.sm),
          Text('$count', style: DeckText.micro(color: DeckPalette.faint)),
        ],
      ),
    );
  }
}

class _DueRow extends ConsumerWidget {
  const _DueRow({required this.board, required this.item});

  final DeckBoard board;
  final _DueItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = item.card;
    final done = card.isDone;
    return Padding(
      padding: const EdgeInsets.only(bottom: DeckSpace.xs),
      // 与「我的一天」同一套行：DeckSurface 圆角 + 令牌间距。
      child: DeckSurface(
        radius: DeckRadius.md,
        padding: const EdgeInsets.fromLTRB(
            DeckSpace.md, DeckSpace.md, DeckSpace.lg, DeckSpace.md),
        onTap: () => showCardDetail(context, board: board, card: card),
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle_outline : Icons.radio_button_unchecked,
              size: 18,
              color: done ? DeckPalette.ok : DeckPalette.faint,
            ),
            const SizedBox(width: DeckSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 标题完整换行，不按一行截断。
                  Text(
                    card.title,
                    style: DeckText.label(
                      color: done ? DeckPalette.faint : DeckPalette.text,
                      weight: FontWeight.w500,
                      height: DeckType.line,
                    ).copyWith(
                      decoration: done ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  const SizedBox(height: DeckSpace.xxs),
                  Row(
                    children: [
                      Container(
                        width: 3,
                        height: 10,
                        decoration: BoxDecoration(
                          color: board.uiColor,
                          borderRadius: DeckRadius.xsAll,
                        ),
                      ),
                      const SizedBox(width: DeckSpace.xs),
                      Flexible(
                        child: Text(
                          item.stack.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DeckText.micro(color: DeckPalette.faint),
                        ),
                      ),
                      if (card.labels.isNotEmpty) ...[
                        const SizedBox(width: DeckSpace.md),
                        LabelDots(labels: card.labels, max: 3),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (card.dueDate != null) DueChip(due: card.dueDate!, done: done),
          ],
        ),
      ),
    );
  }
}
