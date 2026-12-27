// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../sidebar.dart';

class _BoardTile extends ConsumerWidget {
  const _BoardTile({
    required this.board,
    required this.selected,
    this.archived = false,
  });

  final DeckBoard board;
  final bool selected;
  final bool archived;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: GestureDetector(
        // 右键就是这块看板的操作菜单：重命名、颜色、设置、归档、删除，
        // 不用先点进去再右上角找。
        onSecondaryTapDown: (details) => showBoardContextMenu(
          context: context,
          ref: ref,
          board: board,
          globalPosition: details.globalPosition,
        ),
        child: Material(
          color: selected ? DeckPalette.surfaceHi : Colors.transparent,
          borderRadius: DeckRadius.mdAll,
          child: InkWell(
            mouseCursor: DeckCursor.click,
            borderRadius: DeckRadius.mdAll,
            onTap: () {
              // 点看板有两个含义：选中它，并且回到看板面板。只改 id 不切面板的话，
              // 停在「我的一天」上点看板会毫无反应，看起来就像卡死在那一页。
              ref.read(panelViewProvider.notifier).state = PanelView.board;
              ref.read(deckActionsProvider).selectBoard(board.id);
              // 手机上选完看板就把抽屉收起来，别挡着列。
              ref.read(sidebarDrawerProvider.notifier).state = false;
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: board.uiColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      board.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: DeckType.body,
                        color: selected ? DeckPalette.text : DeckPalette.sub,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (archived)
                    IconBtn(
                      icon: Icons.unarchive_outlined,
                      tooltip: context.s.restore,
                      size: 14,
                      onTap: () => ref
                          .read(deckActionsProvider)
                          .setBoardArchived(board, false),
                    )
                  else if (board.archived)
                    Icon(Icons.archive_outlined,
                        size: 12, color: DeckPalette.faint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
