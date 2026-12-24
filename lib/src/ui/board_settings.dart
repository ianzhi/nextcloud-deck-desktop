// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'design/components.dart';
import 'dialogs.dart';
import 'widgets.dart';
import 'theme.dart';

/// 看板设置。
///
/// Deck 的板级能力散在几个路由上（标签、ACL、config），但用户只认「这个板
/// 的设置」这一个入口，所以统一收在这里，按分区往下加。
Future<void> showBoardSettings(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _BoardSettingsDialog(board: board),
  );
}

class _BoardSettingsDialog extends ConsumerWidget {
  const _BoardSettingsDialog({required this.board});

  final DeckBoard board;

  /// 每次操作后重新拉一遍板详情：标签/权限的写接口都只回自己那一段，
  /// 与其在本地拼，不如让服务端说了算。
  Future<void> _afterChange(WidgetRef ref) async {
    ref.invalidate(boardProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 对话框里的 board 用内存里的最新版本，删完标签立刻消失。
    final live = ref.watch(boardProvider).valueOrNull;
    final current = live != null && live.id == board.id ? live : board;

    return AlertDialog(
      backgroundColor: DeckPalette.surface,
      titlePadding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, DeckSpace.xxl, DeckSpace.md, 0),
      title: Row(
        children: [
          Expanded(
            child: Text(
              context.s.boardSettings,
              style: DeckText.label(
                  color: DeckPalette.text, weight: FontWeight.w600),
            ),
          ),
          IconBtn(
            icon: Icons.close,
            tooltip: context.s.cancel,
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _LabelsSection(
                board: current,
                onChanged: () => _afterChange(ref),
              ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(0, 0, DeckSpace.md, DeckSpace.md),
      actions: [
        DeckButton(
          label: context.s.close,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// 标签分区：列出板上标签，支持新建 / 改名换色 / 删除。
class _LabelsSection extends ConsumerWidget {
  const _LabelsSection({required this.board, required this.onChanged});

  final DeckBoard board;
  final VoidCallback onChanged;

  Future<void> _edit(BuildContext context, WidgetRef ref,
      {DeckLabel? label}) async {
    final result = await _showLabelEditor(context, label: label);
    if (result == null) return;
    final actions = ref.read(deckActionsProvider);
    final ok = label == null
        ? await actions.createBoardLabel(board, result.$1, result.$2)
        : await actions.updateBoardLabel(board, label,
            title: result.$1, color: result.$2);
    if (ok) onChanged();
  }

  Future<void> _delete(
      BuildContext context, WidgetRef ref, DeckLabel label) async {
    final ok = await confirm(
      context,
      title: context.s.deleteLabelTitle(label.title),
      detail: context.s.deleteLabelDetail,
      danger: true,
    );
    if (!ok) return;
    final done = await ref.read(deckActionsProvider).deleteBoardLabel(board, label);
    if (done) onChanged();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 没有管理权就别显示改名/删除，服务端也会 403。
    final editable = board.permissions.edit || board.permissions.manage;
    return DeckSection(
      title: context.s.labelsSection,
      description: board.labels.isEmpty ? context.s.noLabelsInBoard : null,
      trailing: editable
          ? DeckButton(
              label: context.s.newLabel,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: () => _edit(context, ref),
            )
          : null,
      children: [
        for (final label in board.labels)
          Padding(
            padding: const EdgeInsets.only(bottom: DeckSpace.xs),
            child: DeckSurface(
              radius: DeckRadius.md,
              padding: const EdgeInsets.fromLTRB(
                  DeckSpace.xl, DeckSpace.md, DeckSpace.md, DeckSpace.md),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: label.uiColor,
                      borderRadius: DeckRadius.xsAll,
                    ),
                  ),
                  const SizedBox(width: DeckSpace.lg),
                  Expanded(
                    child: Text(
                      label.title,
                      style: DeckText.label(color: DeckPalette.text),
                    ),
                  ),
                  if (editable) ...[
                    IconBtn(
                      icon: Icons.edit_outlined,
                      tooltip: context.s.editLabel,
                      onTap: () => _edit(context, ref, label: label),
                    ),
                    IconBtn(
                      icon: Icons.delete_outline,
                      tooltip: context.s.deleteLabelTitle(label.title),
                      color: DeckPalette.danger,
                      onTap: () => _delete(context, ref, label),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// 标签编辑器：名称 + 颜色（6 位十六进制）。返回 `(title, color)`。
Future<(String, String)?> _showLabelEditor(
  BuildContext context, {
  DeckLabel? label,
}) async {
  final titleController = TextEditingController(text: label?.title ?? '');
  final colorController =
      TextEditingController(text: label?.color.replaceAll('#', '') ?? '');
  final result = await showDialog<(String, String)>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: DeckPalette.surface,
      title: Text(
        label == null ? context.s.newLabel : context.s.editLabel,
        style:
            DeckText.label(color: DeckPalette.text, weight: FontWeight.w600),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DeckField(
            controller: titleController,
            autofocus: true,
            hint: context.s.labelNameHint,
          ),
          const SizedBox(height: DeckSpace.lg),
          DeckField(
            controller: colorController,
            hint: context.s.labelColorHint,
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
          label: context.s.ok,
          dense: true,
          onTap: () {
            final title = titleController.text.trim();
            if (title.isEmpty) return;
            final color = colorController.text.trim();
            Navigator.of(context).pop((title, color.isEmpty ? 'FF7A66' : color));
          },
        ),
      ],
    ),
  );
  titleController.dispose();
  colorController.dispose();
  return result;
}
