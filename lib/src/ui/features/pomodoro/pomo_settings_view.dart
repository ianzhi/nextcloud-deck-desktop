// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/pomodoro.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_controller.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_settings.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_sync.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'pomo_export.dart';
import 'pomo_folder_picker.dart';

class PomoSettingsView extends ConsumerWidget {
  const PomoSettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final settings = ref.watch(pomodoroSettingsProvider);
    final controller = ref.read(pomodoroSettingsProvider.notifier);
    final sync = ref.watch(pomodoroSyncProvider);
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    final dir = settings.effectiveSyncDir(chinese: chinese);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        Text(
          s.pomoSettingsTitle,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: DeckPalette.text,
          ),
        ),
        const SizedBox(height: 16),
        _Group(children: [
          _SwitchRow(
            icon: Icons.timer_outlined,
            label: s.pomoEnableTitle,
            subtitle: s.pomoEnableSubtitle,
            value: settings.enabled,
            onChanged: (v) =>
                controller.update(settings.copyWith(enabled: v)),
          ),
        ]),
        const SizedBox(height: 16),
        _SectionLabel(s.pomoSectionDuration),
        _Group(children: [
          _StepperRow(
            icon: Icons.timer_outlined,
            label: s.pomoSetFocus,
            value: settings.focusMinutes,
            min: 1,
            max: 120,
            onChanged: (v) =>
                controller.update(settings.copyWith(focusMinutes: v)),
          ),
          _StepperRow(
            icon: Icons.coffee_outlined,
            label: s.pomoSetShort,
            value: settings.shortBreakMinutes,
            min: 1,
            max: 60,
            onChanged: (v) =>
                controller.update(settings.copyWith(shortBreakMinutes: v)),
          ),
          _StepperRow(
            icon: Icons.nightlight_outlined,
            label: s.pomoSetLong,
            value: settings.longBreakMinutes,
            min: 1,
            max: 60,
            onChanged: (v) =>
                controller.update(settings.copyWith(longBreakMinutes: v)),
          ),
          _StepperRow(
            icon: Icons.repeat,
            label: s.pomoSetLongEvery,
            value: settings.longEvery,
            min: 2,
            max: 12,
            onChanged: (v) =>
                controller.update(settings.copyWith(longEvery: v)),
          ),
        ]),
        const SizedBox(height: 16),
        _SectionLabel(s.pomoSectionAuto),
        _Group(children: [
          _SwitchRow(
            label: s.pomoAutoBreak,
            value: settings.autoStartBreak,
            onChanged: (v) =>
                controller.update(settings.copyWith(autoStartBreak: v)),
          ),
          _SwitchRow(
            label: s.pomoAutoFocus,
            value: settings.autoStartFocus,
            onChanged: (v) =>
                controller.update(settings.copyWith(autoStartFocus: v)),
          ),
          _SwitchRow(
            label: s.pomoEndNotify,
            value: settings.endNotification,
            onChanged: (v) =>
                controller.update(settings.copyWith(endNotification: v)),
          ),
        ]),
        const SizedBox(height: 16),
        _SectionLabel(s.pomoSectionRecords),
        _Group(children: [
          _SwitchRow(
            icon: Icons.cloud_outlined,
            label: s.pomoSyncToggle,
            subtitle: s.pomoSyncSubtitle,
            value: settings.syncEnabled,
            onChanged: (v) async {
              await controller.update(settings.copyWith(syncEnabled: v));
              if (v && context.mounted) {
                await ref
                    .read(pomodoroSyncProvider.notifier)
                    .syncNow(chinese: chinese);
              }
            },
          ),
          _ChevronRow(
            icon: Icons.folder_outlined,
            label: s.pomoSyncDir,
            detail: dir,
            onTap: () => _pickFolder(context, ref, chinese),
          ),
          _SyncNowRow(sync: sync, chinese: chinese),
          _ChevronRow(
            icon: Icons.download_outlined,
            label: s.pomoExportCsv,
            onTap: () => exportPomodoroCsv(context, ref),
          ),
          _ChevronRow(
            icon: Icons.delete_outline,
            label: s.pomoClearLocal,
            danger: true,
            onTap: () => _confirmClear(context, ref),
          ),
        ]),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            chinese
                ? '每台设备只写自己的记录分片（records/设备/日期.jsonl），多端不会互相覆盖；换设备或重装后历史仍在，同步时按记录合并。'
                : 'Each device writes its own shard (records/device/date.jsonl), so devices never overwrite each other; history survives reinstall and merges on sync.',
            style: TextStyle(fontSize: 10.5, height: 1.5, color: DeckPalette.faint),
          ),
        ),
      ],
    );
  }

  Future<void> _pickFolder(
      BuildContext context, WidgetRef ref, bool chinese) async {
    final current = ref.read(pomodoroSettingsProvider);
    final fallback = chinese
        ? PomodoroSettings.defaultDirZh
        : PomodoroSettings.defaultDirEn;
    final picked = await showPomoFolderPicker(
      context,
      initialDir: current.effectiveSyncDir(chinese: chinese),
      defaultDir: fallback,
    );
    if (picked == null) return;
    final next = ref.read(pomodoroSettingsProvider);
    // 选回当前语言的默认目录时不固化自定义值，保留「默认目录随语言变化」。
    final isDefault = picked == fallback;
    await ref.read(pomodoroSettingsProvider.notifier).update(
          next.copyWith(
            syncDir: isDefault ? null : picked,
            clearSyncDir: isDefault,
          ),
        );
  }

  Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
    final s = context.s;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DeckPalette.surface,
        title: Text(s.pomoClearConfirmTitle,
            style: TextStyle(fontSize: 15, color: DeckPalette.text)),
        content: Text(
          s.pomoClearConfirmBody,
          style: TextStyle(fontSize: 12.5, color: DeckPalette.sub),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              s.pomoClearLocal,
              style: TextStyle(color: DeckPalette.danger),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final account = ref.read(activeAccountProvider)?.id ?? '';
    await ref.read(pomodoroStoreProvider).clearLocal(account);
    ref.read(pomodoroRevisionProvider.notifier).state++;
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.pomoCleared)));
    }
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 7),
      child: Text(
        text,
        style: TextStyle(fontSize: 11.5, color: DeckPalette.faint),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(height: 1, indent: 15, color: DeckPalette.divider),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: DeckPalette.faint),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label,
                style: TextStyle(fontSize: 13.5, color: DeckPalette.text)),
          ),
          _StepButton(
            icon: Icons.remove,
            onTap: value > min ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 44,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: DeckPalette.text),
            ),
          ),
          _StepButton(
            icon: Icons.add,
            onTap: value < max ? () => onChanged(value + 1) : null,
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color: DeckPalette.surfaceHi,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 30,
          height: 30,
          child: Icon(
            icon,
            size: 16,
            color: enabled ? DeckPalette.text : DeckPalette.faint,
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    this.icon,
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData? icon;
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: DeckPalette.faint),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style:
                        TextStyle(fontSize: 13.5, color: DeckPalette.text)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!,
                      style: TextStyle(
                          fontSize: 11, color: DeckPalette.faint)),
                ],
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: DeckPalette.accent,
          ),
        ],
      ),
    );
  }
}

class _ChevronRow extends StatelessWidget {
  const _ChevronRow({
    this.icon,
    required this.label,
    this.detail,
    this.danger = false,
    required this.onTap,
  });

  final IconData? icon;
  final String label;
  final String? detail;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = danger ? DeckPalette.danger : DeckPalette.text;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: DeckPalette.faint),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: TextStyle(fontSize: 13.5, color: color)),
                  if (detail != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11, color: DeckPalette.faint),
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: DeckPalette.faint),
          ],
        ),
      ),
    );
  }
}

class _SyncNowRow extends ConsumerWidget {
  const _SyncNowRow({required this.sync, required this.chinese});

  final PomoSyncState sync;
  final bool chinese;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final enabled = ref.watch(
      pomodoroSettingsProvider.select((x) => x.syncEnabled),
    );

    String detail;
    if (sync.running) {
      detail = s.pomoSyncing;
    } else if (sync.error != null) {
      detail = s.pomoSyncFailed(sync.error!);
    } else if (sync.lastAt != null) {
      final t = sync.lastAt!;
      final hh = t.hour.toString().padLeft(2, '0');
      final mm = t.minute.toString().padLeft(2, '0');
      detail = s.pomoLastSync('$hh:$mm', sync.uploaded);
    } else {
      detail = s.pomoSyncNever;
    }

    return InkWell(
      onTap: (!enabled || sync.running)
          ? null
          : () => ref
              .read(pomodoroSyncProvider.notifier)
              .syncNow(chinese: chinese),
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(Icons.sync, size: 18, color: DeckPalette.faint),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.pomoSyncNow,
                        style: TextStyle(
                            fontSize: 13.5, color: DeckPalette.text)),
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: sync.error != null
                            ? DeckPalette.danger
                            : DeckPalette.faint,
                      ),
                    ),
                  ],
                ),
              ),
              if (sync.running)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(Icons.chevron_right,
                    size: 18, color: DeckPalette.faint),
            ],
          ),
        ),
      ),
    );
  }
}

/// 桌面主设置页里的番茄钟分组。
///
/// 总开关必须常驻可见：关闭后番茄的其它入口（侧栏 / 托盘 / 悬浮条 / 通知
/// 跳转）全部隐藏，用户只能从这里重新打开。开启时再给一行进入完整设置。
class PomoSettingsEntryGroup extends ConsumerWidget {
  const PomoSettingsEntryGroup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final settings = ref.watch(pomodoroSettingsProvider);
    final notifier = ref.read(pomodoroSettingsProvider.notifier);
    return DeckGroup(
      label: s.pomoTitle,
      children: [
        _SwitchRow(
          icon: Icons.timer_outlined,
          label: s.pomoEnableTitle,
          subtitle: s.pomoEnableSubtitle,
          value: settings.enabled,
          onChanged: (value) =>
              notifier.update(settings.copyWith(enabled: value)),
        ),
        if (settings.enabled)
          DeckRow(
            icon: Icons.tune,
            title: s.pomoSettingsTitle,
            chevron: true,
            onTap: () => ref.read(panelViewProvider.notifier).state =
                PanelView.pomodoro,
          ),
      ],
    );
  }
}
