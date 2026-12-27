// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面托盘里的「新建卡片」：不切看板也能记一条。
///
/// 落到当前看板的第一列（Deck 自己不提供"收件箱"概念），
/// 提交后顺手把窗口切到那块看板，免得用户找不到刚建的东西。
Future<void> showQuickAddCard(BuildContext context, WidgetRef ref) async {
  final board = await ref.read(boardRemoteProvider.future);
  if (!context.mounted) return;
  if (board == null) return;
  final stacks = board.activeStacks;
  if (stacks.isEmpty) return;
  final stack = stacks.first;

  final title = await showDeckDialog<String>(
    context: context,
    builder: (context) => _QuickAddDialog(stackTitle: stack.title),
  );
  if (title == null || title.trim().isEmpty) return;

  final actions = ref.read(deckActionsProvider);
  await actions.selectBoard(board.id);
  await actions.createCard(stack, title.trim());
}

class _QuickAddDialog extends StatefulWidget {
  const _QuickAddDialog({required this.stackTitle});

  final String stackTitle;

  @override
  State<_QuickAddDialog> createState() => _QuickAddDialogState();
}

class _QuickAddDialogState extends State<_QuickAddDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return DeckDialog(
      title: context.s.addCard,
      subtitle: widget.stackTitle,
      icon: Icons.add_task,
      width: DeckDialogWidth.sm,
      onClose: () => Navigator.of(context).pop(),
      actions: [
        DeckButton(
          label: context.s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
        DeckButton(
          label: context.s.addCard,
          dense: true,
          onTap: _submit,
        ),
      ],
      child: DeckField(
        controller: _controller,
        autofocus: true,
        hint: context.s.addCardHint,
        onSubmitted: (_) => _submit(),
      ),
    );
  }
}
