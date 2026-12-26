// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 让用户输入一段文本（重命名看板/列、新建列、编辑评论等）。
///
/// 默认单行回车即提交；多行场景（评论）传 `maxLines` 并把 [confirmLabel]
/// 换成「保存」，回车不直接提交，避免把换行吃掉。
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  int maxLines = 1,
  String? confirmLabel,
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: DeckPalette.surface,
      title: Text(title,
          style:
              DeckText.label(color: DeckPalette.text, weight: FontWeight.w600)),
      content: DeckField(
        controller: controller,
        autofocus: true,
        hint: hint,
        maxLines: maxLines,
        minLines: maxLines > 1 ? 3 : null,
        onSubmitted: maxLines > 1
            ? null
            : (value) => Navigator.of(context).pop(value.trim()),
      ),
      actions: [
        DeckButton(
          label: context.s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
        DeckButton(
          label: confirmLabel ?? context.s.ok,
          dense: true,
          onTap: () => Navigator.of(context).pop(controller.text.trim()),
        ),
      ],
    ),
  );
  controller.dispose();
  if (result == null || result.isEmpty) return null;
  return result;
}

/// 二次确认。危险操作用红色主按钮。
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? detail,
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: DeckPalette.surface,
      title: Text(title,
          style:
              DeckText.label(color: DeckPalette.text, weight: FontWeight.w600)),
      content: detail == null
          ? null
          : Text(detail, style: DeckText.body(color: DeckPalette.sub)),
      actions: [
        DeckButton(
          label: context.s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(false),
        ),
        _DangerAwareButton(
          label: danger ? context.s.delete : context.s.ok,
          danger: danger,
          onTap: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 危险操作时把主按钮染红，其余跟 DeckButton 一致。
class _DangerAwareButton extends StatelessWidget {
  const _DangerAwareButton({
    required this.label,
    required this.danger,
    required this.onTap,
  });

  final String label;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (!danger) return DeckButton(label: label, dense: true, onTap: onTap);
    return FilledButton(
      onPressed: onTap,
      style: FilledButton.styleFrom(
        backgroundColor: DeckPalette.danger,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 30),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: DeckRadius.mdAll),
        textStyle: const TextStyle(
          fontSize: DeckType.caption,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(label),
    );
  }
}

/// Deck 网页端给看板用的那套颜色，顺序也照它。
const deckBoardColors = <String>[
  '0082c9',
  '31cc7c',
  '317ccc',
  'ff7a66',
  'f34b00',
  'e93223',
  'f5a623',
  'a3a3a3',
];

/// 选看板颜色，返回不带 `#` 的六位十六进制。
Future<String?> pickBoardColor(
  BuildContext context, {
  required String current,
}) async {
  final initial = current.replaceAll('#', '').toLowerCase();
  var selected = deckBoardColors.contains(initial) ? initial : null;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        backgroundColor: DeckPalette.surface,
        title: Text(
          context.s.boardColor,
          style:
              DeckText.label(color: DeckPalette.text, weight: FontWeight.w600),
        ),
        content: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final hex in deckBoardColors)
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => setState(() => selected = hex),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Color(0xFF000000 | int.parse(hex, radix: 16)),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected == hex
                            ? DeckPalette.text
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: selected == hex
                        ? const Icon(Icons.check, size: 18, color: Colors.white)
                        : null,
                  ),
                ),
              ),
          ],
        ),
        actions: [
          DeckButton(
            label: context.s.cancel,
            kind: DeckButtonKind.ghost,
            dense: true,
            onTap: () => Navigator.of(context).pop(),
          ),
          DeckButton(
            label: context.s.save,
            dense: true,
            onTap: selected == null
                ? null
                : () => Navigator.of(context).pop(selected),
          ),
        ],
      ),
    ),
  );
}
