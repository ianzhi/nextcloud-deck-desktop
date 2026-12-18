// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../i18n/strings_scope.dart';
import 'design/components.dart';
import 'theme.dart';

/// 让用户输入一行文本（重命名看板/列、新建列等）。
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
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
        onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
      ),
      actions: [
        DeckButton(
          label: context.s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
        DeckButton(
          label: context.s.ok,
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
