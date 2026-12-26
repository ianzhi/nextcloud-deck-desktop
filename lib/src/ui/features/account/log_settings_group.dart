// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/pages/logs_page.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';

/// 设置页里的「日志」组：开关、保留跨度、存储上限、查看、清理。
///
/// 设计稿 09 帧：跨度和上限都是一行「当前值 + 箭头」，点开同一套单选弹窗；
/// 清理用行内链接按钮（danger 色调），不放实心按钮——它不是这页的主操作。
class LogSettingsGroup extends ConsumerStatefulWidget {
  const LogSettingsGroup({super.key});

  @override
  ConsumerState<LogSettingsGroup> createState() => _LogSettingsGroupState();
}

class _LogSettingsGroupState extends ConsumerState<LogSettingsGroup> {
  static const List<int> _retentionDays = [1, 3, 7, 30];
  static const List<int> _capMegabytes = [2, 10, 50];

  Future<void> _pickRetention(int current) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => _SingleChoiceDialog<int>(
        title: context.s.logRetentionTitle,
        current: current,
        values: _retentionDays,
        labelOf: (context, days) => context.s.logDays(days),
        hintOf: (context, days) => switch (days) {
          1 => context.s.logKeep1Hint,
          3 => context.s.logKeep3Hint,
          7 => context.s.logKeep7Hint,
          _ => context.s.logKeep30Hint,
        },
      ),
    );
    if (picked == null || picked == current) return;
    await ref.read(accountActionsProvider).setLogRetentionDays(picked);
    _refreshStats();
  }

  Future<void> _pickCap(int current) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => _SingleChoiceDialog<int>(
        title: context.s.logMaxTitle,
        current: current,
        values: _capMegabytes,
        labelOf: (context, megabytes) => context.s.logMegabytes(megabytes),
        hintOf: (context, megabytes) => switch (megabytes) {
          2 => context.s.logCap2Hint,
          10 => context.s.logCap10Hint,
          _ => context.s.logCap50Hint,
        },
      ),
    );
    if (picked == null || picked == current) return;
    await ref.read(accountActionsProvider).setLogMaxMegabytes(picked);
    _refreshStats();
  }

  void _refreshStats() =>
      ref.read(logRevisionProvider.notifier).state++;

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: DeckPalette.surface,
        title: Text(
          context.s.logClearTitle,
          style: DeckText.label(color: DeckPalette.text, weight: FontWeight.w600),
        ),
        content: Text(
          context.s.logClearConfirm,
          style: TextStyle(fontSize: DeckType.body, color: DeckPalette.sub),
        ),
        actions: [
          DeckButton(
            label: context.s.cancel,
            kind: DeckButtonKind.ghost,
            dense: true,
            onTap: () => Navigator.of(context).pop(false),
          ),
          DeckButton(
            label: context.s.logClearLabel,
            kind: DeckButtonKind.danger,
            dense: true,
            onTap: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await ref.read(logServiceProvider).clear();
    if (!mounted) return;
    _refreshStats();
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(context.s.logCleared)),
    );
  }

  void _openViewer() {
    if (MediaQuery.sizeOf(context).width < kCompactBreakpoint) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (context) => const LogsPage()),
      );
      return;
    }
    ref.read(panelViewProvider.notifier).state = PanelView.logs;
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final stats = ref.watch(logStatsProvider).valueOrNull;
    final enabled = settings?.logEnabled ?? true;
    final retention = settings?.logRetentionDays ?? 7;
    final cap = settings?.logMaxMegabytes ?? 10;

    return DeckGroup(
      label: context.s.logSection,
      hint: context.s.settingsGroupLog,
      children: [
        DeckRow(
          icon: Icons.receipt_long_outlined,
          title: context.s.logEnabledLabel,
          hint: context.s.logEnabledHint,
          trailing: Switch.adaptive(
            value: enabled,
            onChanged: (v) async {
              await ref.read(accountActionsProvider).setLogEnabled(v);
              _refreshStats();
            },
          ),
        ),
        DeckRow(
          icon: Icons.schedule_outlined,
          title: context.s.logRetentionLabel,
          hint: context.s.logRetentionHint,
          chevron: true,
          trailing: Text(
            context.s.logDays(retention),
            style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
          ),
          onTap: () => _pickRetention(retention),
        ),
        DeckRow(
          icon: Icons.sd_storage_outlined,
          title: context.s.logMaxLabel,
          hint: context.s.logMaxHint,
          chevron: true,
          trailing: Text(
            context.s.logMegabytes(cap),
            style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
          ),
          onTap: () => _pickCap(cap),
        ),
        DeckRow(
          icon: Icons.article_outlined,
          title: context.s.logViewLabel,
          hint: context.s.logViewHint,
          chevron: true,
          trailing: Text(
            stats == null
                ? ''
                : context.s.logStatsLabel(stats.entries, stats.sizeLabel),
            style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
          ),
          onTap: _openViewer,
        ),
        DeckRow(
          icon: Icons.delete_outline,
          title: context.s.logClearLabel,
          hint: context.s.logClearHint,
          trailing: DeckLinkButton(
            label: context.s.logClearAction,
            color: DeckPalette.danger,
            onTap: _clear,
          ),
        ),
      ],
    );
  }
}

/// 单选弹窗：一行一个选项，标题 + 一句说明，点一行就选中并关闭。
///
/// 跟设计稿 08 帧（保留时间 / 存储上限）同一套结构；底部只留「取消」，
/// 因为点选项本身就是确定。
class _SingleChoiceDialog<T> extends StatelessWidget {
  const _SingleChoiceDialog({
    required this.title,
    required this.current,
    required this.values,
    required this.labelOf,
    required this.hintOf,
  });

  final String title;
  final T current;
  final List<T> values;
  final String Function(BuildContext, T) labelOf;
  final String Function(BuildContext, T) hintOf;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: DeckPalette.surface,
      title: Text(
        title,
        style: DeckText.label(color: DeckPalette.text, weight: FontWeight.w600),
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final value in values)
              _DialogOption(
                title: labelOf(context, value),
                hint: hintOf(context, value),
                selected: value == current,
                onTap: () => Navigator.of(context).pop(value),
              ),
          ],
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
    );
  }
}

class _DialogOption extends StatelessWidget {
  const _DialogOption({
    required this.title,
    required this.hint,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: DeckSpace.md),
          child: Row(
            children: [
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                size: 16,
                color: selected ? DeckPalette.accent : DeckPalette.faint,
              ),
              const SizedBox(width: DeckSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckText.body(color: DeckPalette.text),
                    ),
                    if (hint.isNotEmpty)
                      Text(
                        hint,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: DeckType.micro,
                          color: DeckPalette.faint,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
