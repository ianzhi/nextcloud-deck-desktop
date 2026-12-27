// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/design/tokens.dart';
import 'package:flutter_nc_deck/src/ui/features/board/board_settings.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart' show showArchivedCards;
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 看板级的全部操作只在这里定义一次：看板头部那个下拉、侧栏看板列表的右键菜单
/// 都从这儿取。以前只有头部下拉一个入口，列表里想改块看板得先点进去、
/// 再点右上角，多两步；现在两处说的是同一套话，图标也一致。
enum BoardAction {
  newStack,
  rename,
  color,
  settings,
  archivedCards,
  web,
  archive,
  delete,
}

/// 一条菜单项：动作 + 文案 + 图标。文案不带省略号——菜单本身的箭头已经说明
/// 「点了还有下一步」，再补一个「…」只是噪声。
class BoardActionItem {
  const BoardActionItem(
    this.action,
    this.label,
    this.icon, {
    this.danger = false,
  });

  final BoardAction action;
  final String label;
  final IconData icon;

  /// 破坏性操作：图标和文字用危险色。
  final bool danger;
}

List<BoardActionItem> boardActionItems(BuildContext context, DeckBoard board) {
  final s = context.s;
  return [
    BoardActionItem(
        BoardAction.newStack, s.newStack, Icons.view_column_outlined),
    BoardActionItem(BoardAction.rename, s.renameBoard, Icons.edit_outlined),
    BoardActionItem(BoardAction.color, s.boardColor, Icons.palette_outlined),
    BoardActionItem(BoardAction.settings, s.boardSettings, Icons.tune),
    BoardActionItem(
        BoardAction.archivedCards, s.archivedCards, Icons.inventory_2_outlined),
    BoardActionItem(BoardAction.web, s.openBoardInWeb, Icons.open_in_new),
    BoardActionItem(
      BoardAction.archive,
      board.archived ? s.restore : s.archive,
      board.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
    ),
  ];
}

/// 头部下拉的 itemBuilder：图标 + 文案，最后一条删除单独隔开。
List<PopupMenuEntry<String>> boardMenuEntries(
  BuildContext context,
  DeckBoard board,
) {
  final items = boardActionItems(context, board);
  return [
    for (final item in items) _entry(context, item),
    const PopupMenuDivider(),
    _entry(
      context,
      BoardActionItem(
        BoardAction.delete,
        context.s.deleteBoard,
        Icons.delete_outline,
        danger: true,
      ),
    ),
  ];
}

PopupMenuItem<String> _entry(BuildContext context, BoardActionItem item) {
  final color = item.danger ? DeckPalette.danger : DeckPalette.text;
  return PopupMenuItem<String>(
    value: item.action.name,
    height: 34,
    child: Row(
      children: [
        Icon(item.icon, size: 15, color: color),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: DeckType.body, color: color),
          ),
        ),
      ],
    ),
  );
}

/// 执行一条看板操作。头部下拉和右键菜单共用。
Future<void> runBoardAction(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  BoardAction action,
) async {
  final actions = ref.read(deckActionsProvider);
  switch (action) {
    case BoardAction.newStack:
      await newStackFlow(context, ref, board);
    case BoardAction.rename:
      final name = await promptText(context,
          title: context.s.renameBoard, initial: board.title);
      if (name != null) await actions.renameBoard(board, name);
    case BoardAction.color:
      final color = await pickBoardColor(context, current: board.color);
      if (color != null) await actions.setBoardColor(board, color);
    case BoardAction.settings:
      await showBoardSettings(context, ref, board);
    case BoardAction.archivedCards:
      await showArchivedCards(context, ref, board);
    case BoardAction.web:
      final client = ref.read(deckClientProvider);
      if (client == null) return;
      await launchUrl(Uri.parse(client.boardWebUrl(board.id)),
          mode: LaunchMode.externalApplication);
    case BoardAction.archive:
      await actions.setBoardArchived(board, !board.archived);
    case BoardAction.delete:
      final ok = await confirm(
        context,
        title: context.s.deleteBoardTitle(board.title),
        detail: context.s.deleteBoardDetail,
        danger: true,
      );
      if (ok) await actions.deleteBoard(board);
  }
}

/// 在鼠标位置弹出看板右键菜单。侧栏看板列表用它。
Future<void> showBoardContextMenu({
  required BuildContext context,
  required WidgetRef ref,
  required DeckBoard board,
  required Offset globalPosition,
}) async {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  final size = overlay?.size ?? MediaQuery.sizeOf(context);
  final local = overlay?.globalToLocal(globalPosition) ?? globalPosition;

  final picked = await showMenu<String>(
    context: context,
    color: DeckPalette.surfaceHi,
    position: RelativeRect.fromLTRB(
      local.dx,
      local.dy,
      size.width - local.dx,
      size.height - local.dy,
    ),
    items: boardMenuEntries(context, board),
  );
  if (picked == null || !context.mounted) return;
  await runBoardAction(context, ref, board, BoardAction.values.byName(picked));
}

/// 新建列：问名字再建。头部下拉、右键菜单、空态按钮都用它。
Future<void> newStackFlow(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
) async {
  final name = await promptText(context,
      title: context.s.newStack, hint: context.s.stackNameHint);
  if (name == null) return;
  await ref.read(deckActionsProvider).createStack(board, name);
}
