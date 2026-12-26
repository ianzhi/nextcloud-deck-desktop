// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 弹窗统一外壳的 `showDialog` 入口：所有弹窗都从这两个函数里出。
///
/// 直接把 `DeckDialog` 塞进 `showDialog` 也行，但这里统一了三点：透明底
/// （外框自己画）、可点遮罩关闭、路由名固定，方便测试与调试时认栈。
Future<T?> showDeckDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    builder: builder,
  );
}

/// 二次确认：标题 + 一句说明 + 「取消 / 确定（危险红）」。
///
/// 弹窗正文只放一句说明；要列清单（删某些东西会连带什么）就自己用
/// `DeckDialog` 写，别把一大段文字塞进 [detail]。
Future<bool> confirm(
  BuildContext context, {
  required String title,
  String? detail,
  bool danger = false,
  String? confirmLabel,
  IconData? icon,
}) async {
  final result = await showDeckDialog<bool>(
    context: context,
    builder: (context) => DeckDialog(
      title: title,
      icon: icon ?? (danger ? Icons.warning_amber_rounded : null),
      iconTone: danger ? DeckDialogTone.danger : DeckDialogTone.accent,
      onClose: () => Navigator.of(context).pop(false),
      child: detail == null
          ? null
          : Text(detail, style: DeckText.body(color: DeckPalette.sub)),
      actions: [
        DeckButton(
          label: context.s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(false),
        ),
        DeckButton(
          label: confirmLabel ?? (danger ? context.s.delete : context.s.ok),
          kind: danger ? DeckButtonKind.danger : DeckButtonKind.primary,
          dense: true,
          onTap: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 文本输入：重命名看板/列、新建列、编辑评论等。
///
/// 默认单行回车即提交；多行场景（评论）传 `maxLines` 并把 [confirmLabel]
/// 换成「保存」，回车不直接提交，避免把换行吃掉。
Future<String?> promptText(
  BuildContext context, {
  required String title,
  String? subtitle,
  String initial = '',
  String? hint,
  int maxLines = 1,
  String? confirmLabel,
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDeckDialog<String>(
    context: context,
    builder: (context) => DeckDialog(
      title: title,
      subtitle: subtitle,
      width: DeckDialogWidth.sm,
      onClose: () => Navigator.of(context).pop(),
      child: DeckField(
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

/// 单选列表：点一行即生效并关闭，底部只留「取消」。
///
/// [values] 是待选项，[labelOf] 给出行文字，[detailOf] 可在行右侧挂一句说明
/// （「默认」「服务器时区」）。选中的那一行加底色 + 勾。
Future<T?> showDeckChoice<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required List<T> values,
  required T? value,
  required String Function(T value) labelOf,
  String Function(T value)? hintOf,
  String Function(T value)? detailOf,
  IconData? icon,
  DeckDialogWidth width = DeckDialogWidth.md,
}) async {
  return showDeckDialog<T>(
    context: context,
    builder: (context) => DeckDialog(
      title: title,
      subtitle: subtitle,
      icon: icon,
      width: width,
      onClose: () => Navigator.of(context).pop(),
      flushContent: true,
      contentPadding: const EdgeInsets.fromLTRB(
          DeckSpace.sm, DeckSpace.md, DeckSpace.sm, DeckSpace.md),
      child: Flexible(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in values)
                DeckDialogOption(
                  label: labelOf(item),
                  hint: hintOf?.call(item),
                  detail: detailOf?.call(item),
                  selected: item == value,
                  onTap: () => Navigator.of(context).pop(item),
                ),
            ],
          ),
        ),
      ),
      actions: [
        DeckButton(
          label: context.s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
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
  return showDeckDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => DeckDialog(
        title: context.s.boardColor,
        width: DeckDialogWidth.sm,
        onClose: () => Navigator.of(context).pop(),
        child: Wrap(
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
