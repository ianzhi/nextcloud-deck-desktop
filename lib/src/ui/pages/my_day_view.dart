// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/my_day.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
        // 日期与汇总跟着列表一起滚，不做页面顶部第二层标题——和到期、通知
        // 两个列表页同一个骨架。
        final children = <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: DeckSpace.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  // 用 MaterialLocalizations 而不是 intl 的 DateFormat：它跟着
                  // 应用的语言走，也不需要额外的日期符号初始化。
                  MaterialLocalizations.of(context).formatFullDate(today),
                  style: DeckText.caption(color: DeckPalette.faint),
                ),
                const SizedBox(height: DeckSpace.xxs),
                Text(
                  context.s.myDaySummary(
                    myDay.overdue.length,
                    myDay.today.length,
                  ),
                  style: DeckText.body(color: DeckPalette.sub),
                ),
              ],
            ),
          ),
        ];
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
          children.add(const SizedBox(height: DeckSpace.xl));
        }

        group(context.s.dueOverdue, myDay.overdue, danger: true);
        group(context.s.dueToday, myDay.today);
        group(context.s.myDayAssigned, myDay.assigned);

        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(myDayBoardsProvider);
            await ref.read(myDayProvider.future);
          },
          child: DeckPageWidth(
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: DeckSpace.listPage,
              children: children,
            ),
          ),
        );
      },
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
          Expanded(child: body),
        ],
      );
    }

    // 宽屏：和看板区一样带一条自己的头，别让内容直接顶到窗口上沿。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 页头跟内容一起受「内容宽度」约束：定了宽，标题和列表左边缘才对得上。
        DeckPageWidth(
          child: DeckPageHeader(
            title: context.s.myDay,
            subtitle: null,
            leading: Icon(Icons.wb_sunny_outlined, size: 16, color: DeckPalette.accent),
            padding: const EdgeInsets.fromLTRB(DeckSpace.xxl, 0, DeckSpace.xxl, 0),
            actions: [
              IconBtn(
                icon: Icons.refresh,
                tooltip: context.s.refreshBoards,
                onTap: () => ref.invalidate(myDayBoardsProvider),
              ),
            ],
          ),
        ),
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
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxs, DeckSpace.xs, DeckSpace.xxs, DeckSpace.sm),
      child: Row(
        children: [
          Text(
            title,
            style: DeckText.caption(color: color, weight: FontWeight.w700),
          ),
          const SizedBox(width: DeckSpace.sm),
          Text(
            '$count',
            style: DeckText.micro(color: DeckPalette.faint),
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
      padding: const EdgeInsets.only(bottom: DeckSpace.xs),
      // 统一用 DeckSurface：圆角、描边、高亮、点击都跟全站其它卡片一致，
      // 不在这里自己拼 BoxDecoration。
      child: DeckSurface(
        radius: DeckRadius.md,
        padding: const EdgeInsets.fromLTRB(
            DeckSpace.lg, DeckSpace.sm, DeckSpace.lg, DeckSpace.sm),
        onTap: () => showCardDetail(context, board: item.board, card: card),
        child: Row(
          children: [
            // 勾选框占 18 的槽位，和「到期」的行同一个起点；热区靠上下留白
            // 撑到 44 高，不再用带内边距的 IconBtn——那会把标题整体往右推。
            Tooltip(
              message: done ? context.s.markUndone : context.s.markDone,
              child: MouseRegion(
                cursor: DeckCursor.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => ref
                      .read(deckActionsProvider)
                      .setCardDone(item.board, card, !done),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: DeckSpace.md),
                    child: Icon(
                      done ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 18,
                      color: done ? DeckPalette.ok : DeckPalette.faint,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: DeckSpace.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 标题整段换行显示：手机上多长都看得全，
                  // 截断成一行反而逼人点进去确认是哪张卡。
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
                          color: item.board.uiColor,
                          borderRadius: DeckRadius.xsAll,
                        ),
                      ),
                      const SizedBox(width: DeckSpace.xs),
                      Flexible(
                        child: Text(
                          '${item.board.title} · ${item.stack.title}',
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
