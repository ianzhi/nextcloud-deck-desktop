// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/logs_page.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';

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

  /// 这一组默认在设置页的折叠下方，统计要扫一遍日志目录。
  /// 先让这一帧画完再去扫：本行没有数字只是一瞬，页面不该为它等一个磁盘扫描。
  bool _statsReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _statsReady = true);
    });
  }

  Future<void> _pickRetention(int current) async {
    final picked = await showDeckChoice<int>(
      context: context,
      title: context.s.logRetentionTitle,
      value: current,
      values: _retentionDays,
      labelOf: (days) => context.s.logDays(days),
      hintOf: (days) => switch (days) {
        1 => context.s.logKeep1Hint,
        3 => context.s.logKeep3Hint,
        7 => context.s.logKeep7Hint,
        _ => context.s.logKeep30Hint,
      },
    );
    if (picked == null || picked == current) return;
    await ref.read(accountActionsProvider).setLogRetentionDays(picked);
    _refreshStats();
  }

  Future<void> _pickCap(int current) async {
    final picked = await showDeckChoice<int>(
      context: context,
      title: context.s.logMaxTitle,
      value: current,
      values: _capMegabytes,
      labelOf: (megabytes) => context.s.logMegabytes(megabytes),
      hintOf: (megabytes) => switch (megabytes) {
        2 => context.s.logCap2Hint,
        10 => context.s.logCap10Hint,
        _ => context.s.logCap50Hint,
      },
    );
    if (picked == null || picked == current) return;
    await ref.read(accountActionsProvider).setLogMaxMegabytes(picked);
    _refreshStats();
  }

  void _refreshStats() => ref.read(logRevisionProvider.notifier).state++;

  Future<void> _clear() async {
    final ok = await confirm(
      context,
      title: context.s.logClearTitle,
      detail: context.s.logClearConfirm,
      danger: true,
      confirmLabel: context.s.logClearLabel,
    );
    if (!ok || !mounted) return;
    await ref.read(logServiceProvider).clear();
    if (!mounted) return;
    _refreshStats();
    context.toastSuccess(context.s.logCleared);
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
    final stats = _statsReady ? ref.watch(logStatsProvider).valueOrNull : null;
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
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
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
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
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
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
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
