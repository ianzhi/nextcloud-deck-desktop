// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/my_day.dart';
import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'card_detail.dart';
import 'design/components.dart';
import 'mobile_title_bar.dart';
import 'responsive.dart';
import 'theme.dart';
import 'widgets.dart';

/// 「我的一天」：跨看板看"今天该我干的"，不挑看板也不用逐个翻列。
///
/// 三组：已逾期、今天到期、指派给我（还没排日期）。点一条直接进卡片详情，
/// 勾选框能就地完成，省得为了打个勾点进去再出来。
class MyDayView extends ConsumerWidget {
  const MyDayView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final myDayAsync = ref.watch(myDayProvider);
    final compact = isCompactWidth(context);
    final today = DateTime.now();

    final body = myDayAsync.when(
      skipLoadingOnRefresh: true,
      loading: () => const Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      error: (e, _) => EmptyHint(
        icon: Icons.error_outline,
        title: context.s.myDayEmpty,
        detail: '$e',
        action: PrimaryButton(
          label: context.s.refreshBoards,
          dense: true,
          onTap: () => ref.invalidate(myDayBoardsProvider),
        ),
      ),
      data: (myDay) {
        if (myDay.isEmpty) {
          return EmptyHint(
            icon: Icons.wb_sunny_outlined,
            title: context.s.myDayEmpty,
            detail: context.s.myDayEmptyHint,
            action: compact
                ? null
                : PrimaryButton(
                    label: context.s.refreshBoards,
                    dense: true,
                    onTap: () => ref.invalidate(myDayBoardsProvider),
                  ),
          );
        }
        final children = <Widget>[];
        void group(String title, List<MyDayItem> items, {bool danger = false}) {
          if (items.isEmpty) return;
          children.add(_GroupHeader(
            title: title,
            count: items.length,
            danger: danger,
          ));
          for (final item in items) {
            children.add(_MyDayRow(item: item));
          }
          children.add(const SizedBox(height: 12));
        }

        group(context.s.dueOverdue, myDay.overdue, danger: true);
        group(context.s.dueToday, myDay.today);
        group(context.s.myDayAssigned, myDay.assigned);

        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(myDayBoardsProvider);
            await ref.read(myDayProvider.future);
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
            children: children,
          ),
        );
      },
    );

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          // 用 MaterialLocalizations 而不是 intl 的 DateFormat：它跟着应用的
          // 语言走，也不需要额外的日期符号初始化。
          MaterialLocalizations.of(context).formatFullDate(today),
          style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
        ),
        const SizedBox(height: 2),
        Text(
          context.s.myDaySummary(
            myDayAsync.valueOrNull?.overdue.length ?? 0,
            myDayAsync.valueOrNull?.today.length ?? 0,
          ),
          style: TextStyle(fontSize: DeckType.body, color: DeckPalette.sub),
        ),
        const SizedBox(height: 12),
      ],
    );

    if (compact) {
      return Column(
        children: [
          MobileTitleBar(
            title: context.s.myDay,
            leading: TitleBarAction(
              icon: Icons.menu,
              tooltip: context.s.boards,
              color: DeckPalette.text,
              onTap: () => ref.read(sidebarDrawerProvider.notifier).state =
                  !ref.read(sidebarDrawerProvider),
            ),
            actions: [
              TitleBarAction(
                icon: Icons.refresh,
                tooltip: context.s.refreshBoards,
                onTap: () => ref.invalidate(myDayBoardsProvider),
              ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [header, Expanded(child: body)],
              ),
            ),
          ),
        ],
      );
    }

    // 宽屏：和看板区一样带一条自己的头，别让内容直接顶到窗口上沿。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
          child: Row(
            children: [
              Icon(Icons.wb_sunny_outlined,
                  size: 16, color: DeckPalette.accent),
              const SizedBox(width: 8),
              Text(
                context.s.myDay,
                style: TextStyle(
                  fontSize: DeckType.title,
                  fontWeight: FontWeight.w700,
                  color: DeckPalette.text,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: header),
              IconBtn(
                icon: Icons.refresh,
                tooltip: context.s.refreshBoards,
                onTap: () => ref.invalidate(myDayBoardsProvider),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(child: body),
      ],
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.title,
    required this.count,
    this.danger = false,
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
            style: TextStyle(fontSize: DeckType.micro, color: DeckPalette.faint),
          ),
        ],
      ),
    );
  }
}

class _MyDayRow extends ConsumerWidget {
  const _MyDayRow({required this.item});

  final MyDayItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = item.card;
    final done = card.isDone;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: InkWell(
        borderRadius: DeckRadius.smAll,
        onTap: () =>
            showCardDetail(context, board: item.board, card: card),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
          decoration: BoxDecoration(
            color: DeckPalette.surface,
            borderRadius: DeckRadius.smAll,
            border: Border.all(color: DeckPalette.border.withOpacity(0.6)),
          ),
          child: Row(
            children: [
              IconBtn(
                icon: done
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                tooltip: done ? context.s.markUndone : context.s.markDone,
                color: done ? DeckPalette.ok : DeckPalette.faint,
                onTap: () => ref
                    .read(deckActionsProvider)
                    .setCardDone(item.board, card, !done),
              ),
              const SizedBox(width: 4),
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
                            color: item.board.uiColor,
                            borderRadius: DeckRadius.xsAll,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '${item.board.title} · ${item.stack.title}',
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
