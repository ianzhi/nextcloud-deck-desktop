// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'theme.dart';
import 'widgets.dart';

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
      title: Text(title, style: TextStyle(fontSize: 14, color: DeckPalette.text)),
      content: TextField(
        controller: controller,
        autofocus: true,
        style: TextStyle(fontSize: 13, color: DeckPalette.text),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontSize: 12, color: DeckPalette.faint),
          filled: true,
          fillColor: DeckPalette.surfaceHi,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text('取消', style: TextStyle(color: DeckPalette.sub)),
        ),
        PrimaryButton(
          label: '确定',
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
      title: Text(title, style: TextStyle(fontSize: 14, color: DeckPalette.text)),
      content: detail == null
          ? null
          : Text(detail, style: TextStyle(fontSize: 12.5, color: DeckPalette.sub)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('取消', style: TextStyle(color: DeckPalette.sub)),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: danger ? DeckPalette.danger : DeckPalette.accent,
            minimumSize: const Size(0, 32),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          child: Text(danger ? '删除' : '确定'),
        ),
      ],
    ),
  );
  return result ?? false;
}
