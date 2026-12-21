// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'card_detail.dart';
import 'design/components.dart';
import 'design/tokens.dart';
import 'theme.dart';
import 'widgets.dart';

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
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final weekEnd = today.add(const Duration(days: 7));

    final groups = <_Bucket, List<_DueItem>>{
      for (final b in _Bucket.values) b: <_DueItem>[],
    };

    for (final stack in board.activeStacks) {
      for (final card in stack.activeCards) {
        if (!filters.matches(card)) continue;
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
      children.add(const SizedBox(height: 10));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
      children: children,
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
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 6),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: DeckType.caption,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style:
                TextStyle(fontSize: DeckType.micro, color: DeckPalette.faint),
          ),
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
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        onTap: () => showCardDetail(context, board: board, card: card),
        borderRadius: DeckRadius.smAll,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: DeckPalette.surface,
            borderRadius: DeckRadius.smAll,
            border: Border.all(color: DeckPalette.border.withOpacity(0.6)),
          ),
          child: Row(
            children: [
              Icon(
                done
                    ? Icons.check_circle_outline
                    : Icons.radio_button_unchecked,
                size: 14,
                color: done ? DeckPalette.ok : DeckPalette.faint,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: DeckType.body,
                        color: done ? DeckPalette.faint : DeckPalette.text,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    const SizedBox(height: 3),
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
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            item.stack.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: DeckType.micro,
                              color: DeckPalette.faint,
                            ),
                          ),
                        ),
                        if (card.labels.isNotEmpty) ...[
                          const SizedBox(width: 8),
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
      ),
    );
  }
}
