// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../board_view.dart';

/// 顶部同步状态条：离线、待同步条数、上次同步时间。
///
/// 只在「缓存副本可能和服务端不一致」时才出来，平时不占地方。
class _SyncBar extends ConsumerWidget {
  const _SyncBar();

  static String _ago(DateTime time) {
    final diff = DateTime.now().difference(time);
    final s = DeckStrings.current;
    if (diff.inMinutes < 1) return s.justNow;
    if (diff.inMinutes < 60) return s.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return s.hoursAgo(diff.inHours);
    return s.daysAgo(diff.inDays);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    if (!sync.needsAttention && !sync.syncing) return const SizedBox.shrink();

    final last = sync.lastSyncedAt;
    final degraded = sync.offline || sync.serverDown;
    final banner = sync.banner(DeckStrings.current);
    final parts = <String>[
      if (sync.syncing) DeckStrings.current.syncing,
      if (banner != null) banner,
      if (last != null && !sync.syncing)
        DeckStrings.current.lastSync(_ago(last)),
      if (sync.pending > 0) DeckStrings.current.pendingSync(sync.pending),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 5, 8, 5),
      color: (degraded ? DeckPalette.warn : DeckPalette.sub)
          .withValues(alpha: 0.10),
      child: Row(
        children: [
          Icon(
            sync.offline
                ? Icons.cloud_off_outlined
                : degraded
                    ? Icons.dns_outlined
                    : Icons.sync_problem_outlined,
            size: 13,
            color: degraded ? DeckPalette.warn : DeckPalette.sub,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              parts.join(' · '),
              style:
                  TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
            ),
          ),
          if (sync.flushing || sync.syncing)
            const Padding(
              padding: EdgeInsets.only(right: 10),
              child: SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
            )
          else
            DeckLinkButton(
              label: DeckStrings.current.syncNow,
              color: DeckPalette.sub,
              onTap: () =>
                  ref.read(syncControllerProvider.notifier).syncNow(),
            ),
        ],
      ),
    );
  }
}


class _BoardMenu extends ConsumerWidget {
  const _BoardMenu({required this.board});

  final DeckBoard board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: context.s.boardMenu,
      color: DeckPalette.surfaceHi,
      icon: Icon(Icons.more_horiz, size: 16, color: DeckPalette.sub),
      onSelected: (value) =>
          runBoardAction(context, ref, board, BoardAction.values.byName(value)),
      itemBuilder: (context) => boardMenuEntries(context, board),
    );
  }
}


/// 视图切换：三选一的菜单，不是「点一下换下一个」。
///
/// 宽屏用分段控件（三个选项一眼看全），窄屏用菜单（标题栏放不下三段文字）。
class _ViewModeMenu extends ConsumerWidget {
  const _ViewModeMenu({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(boardViewModeProvider);
    void pick(BoardViewMode next) {
      if (next == mode) return;
      ref.read(boardViewModeProvider.notifier).state = next;
    }

    if (compact) {
      return PopupMenuButton<BoardViewMode>(
        tooltip: context.s.viewLabel,
        color: DeckPalette.surfaceHi,
        padding: EdgeInsets.zero,
        onSelected: pick,
        icon: Icon(_modeIcon(mode), size: 18, color: DeckPalette.text),
        itemBuilder: (context) => [
          for (final option in BoardViewMode.values)
            PopupMenuItem<BoardViewMode>(
              value: option,
              height: 36,
              child: Row(
                children: [
                  Icon(_modeIcon(option),
                      size: 15,
                      color: option == mode
                          ? DeckPalette.accent
                          : DeckPalette.sub),
                  const SizedBox(width: 10),
                  Text(
                    _modeLabel(context, option),
                    style: TextStyle(
                      fontSize: DeckType.body,
                      color: option == mode
                          ? DeckPalette.accent
                          : DeckPalette.text,
                      fontWeight:
                          option == mode ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    return Tooltip(
      message: context.s.viewLabel,
      child: DeckSegmented<BoardViewMode>(
        values: BoardViewMode.values,
        value: mode,
        labelOf: _modeLabel,
        iconOf: _modeIcon,
        onChanged: pick,
        size: DeckSegSize.compact,
      ),
    );
  }
}


/// 头部工具区里的竖分隔线：把「视图切换」和「筛选 / 刷新」分组。
class _VLine extends StatelessWidget {
  const _VLine();

  @override
  Widget build(BuildContext context) {
    return const DeckHairline(vertical: true, indent: DeckSpace.xs);
  }
}


class _AddStackTile extends StatelessWidget {
  const _AddStackTile({required this.board, required this.width});

  final DeckBoard board;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width.clamp(180.0, 268.0),
      child: Align(
        alignment: Alignment.topCenter,
        child: Consumer(
          builder: (context, ref, _) => TextButton.icon(
            onPressed: () => newStackFlow(context, ref, board),
            icon: const Icon(Icons.add, size: 15),
            label: Text(context.s.newStack,
                style: const TextStyle(fontSize: DeckType.body)),
            style: TextButton.styleFrom(
              foregroundColor: DeckPalette.sub,
              backgroundColor: DeckPalette.surface.withValues(alpha: 0.5),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: DeckRadius.lgAll,
                side: BorderSide(color: DeckPalette.border),
              ),
            ),
          ),
        ),
      ),
    );
  }
}


/// 多选模式下的底部操作条：归档 / 删除选中的卡片。
class _SelectionBar extends ConsumerWidget {
  const _SelectionBar({required this.board});

  final DeckBoard board;

  List<DeckCard> _selectedOf(WidgetRef ref) {
    final ids = ref.watch(selectedCardsProvider);
    return [
      for (final stack in board.stacks)
        for (final card in stack.cards)
          if (ids.contains(card.id)) card,
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = _selectedOf(ref);
    final actions = ref.read(deckActionsProvider);

    return Container(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        border: Border(top: BorderSide(color: DeckPalette.border)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      child: Row(
        children: [
          Text(
            context.s.selectedCount(cards.length),
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
          ),
          const Spacer(),
          DeckLinkButton(
            label: context.s.archiveSelected,
            dense: false,
            color: DeckPalette.text,
            onTap: () async {
              // 一张一张发：批量接口 Deck 没有，逐条走同一套本地应用 + 排队逻辑
              // 反而不会因为中间失败整批回滚。
              for (final card in cards) {
                await actions.archiveCard(board, card);
              }
              ref.read(selectedCardsProvider.notifier).state = const {};
            },
          ),
          DeckLinkButton(
            label: context.s.deleteSelected,
            dense: false,
            color: DeckPalette.danger,
            onTap: () async {
              final ok = await confirm(
                context,
                title: context.s.selectedCount(cards.length),
                detail: context.s.deleteCardDetail,
                danger: true,
              );
              if (!ok) return;
              for (final card in cards) {
                await actions.deleteCard(board, card);
              }
              ref.read(selectedCardsProvider.notifier).state = const {};
            },
          ),
          const SizedBox(width: 2),
          IconBtn(
            icon: Icons.close,
            tooltip: context.s.clearSelection,
            onTap: () =>
                ref.read(selectedCardsProvider.notifier).state = const {},
          ),
        ],
      ),
    );
  }
}

IconData _modeIcon(BoardViewMode mode) {
  switch (mode) {
    case BoardViewMode.columns:
      return Icons.view_column_outlined;
    case BoardViewMode.due:
      return Icons.event_note_outlined;
    case BoardViewMode.timeline:
      return Icons.timeline_outlined;
  }
}

String _modeLabel(BuildContext context, BoardViewMode mode) {
  switch (mode) {
    case BoardViewMode.columns:
      return context.s.viewColumns;
    case BoardViewMode.due:
      return context.s.viewDue;
    case BoardViewMode.timeline:
      return context.s.viewTimeline;
  }
}
