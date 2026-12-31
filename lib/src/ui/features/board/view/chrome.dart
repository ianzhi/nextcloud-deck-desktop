// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'board_view.dart';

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
