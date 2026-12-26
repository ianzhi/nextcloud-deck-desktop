// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面托盘里的「新建卡片」：不切看板也能记一条。
///
/// 落到当前看板的第一列（Deck 自己不提供"收件箱"概念），
/// 提交后顺手把窗口切到那块看板，免得用户找不到刚建的东西。
Future<void> showQuickAddCard(BuildContext context, WidgetRef ref) async {
  final board = await ref.read(boardProvider.future);
  if (!context.mounted) return;
  if (board == null) return;
  final stacks = board.activeStacks;
  if (stacks.isEmpty) return;
  final stack = stacks.first;

  final title = await showDialog<String>(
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
    return Dialog(
      backgroundColor: DeckPalette.surface,
      shape: RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              DeckSpace.xl, DeckSpace.xl, DeckSpace.xl, DeckSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.s.addCard,
                      style: TextStyle(
                        fontSize: DeckType.title,
                        fontWeight: FontWeight.w600,
                        color: DeckPalette.text,
                      ),
                    ),
                  ),
                  IconBtn(
                    icon: Icons.close,
                    tooltip: context.s.close,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              DeckField(
                controller: _controller,
                autofocus: true,
                hint: context.s.addCardHint,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 6),
              Text(
                widget.stackTitle,
                style: TextStyle(
                  fontSize: DeckType.caption,
                  color: DeckPalette.faint,
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: PrimaryButton(
                  label: context.s.addCard,
                  dense: true,
                  onTap: _submit,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
