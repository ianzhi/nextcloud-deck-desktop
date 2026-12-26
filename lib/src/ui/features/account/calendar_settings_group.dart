// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/system_calendar.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';

/// 设置页里的「日历」组：卡片到期日单向写进系统日历。
///
/// 桌面设置页和手机通知设置页共用这一块，避免两处各写一套。
class CalendarSettingsGroup extends ConsumerStatefulWidget {
  const CalendarSettingsGroup({super.key});

  @override
  ConsumerState<CalendarSettingsGroup> createState() =>
      _CalendarSettingsGroupState();
}

class _CalendarSettingsGroupState extends ConsumerState<CalendarSettingsGroup> {
  bool _busy = false;

  /// 「写入哪个日历」这一行要显示日历名字，名字得问系统。问不到就显示默认名。
  String? _targetName;
  String? _resolvedFor;

  Future<void> _toggle(bool enabled) async {
    setState(() => _busy = true);
    var ok = false;
    try {
      ok = await ref.read(accountActionsProvider).setCalendarSync(enabled);
    } catch (_) {
      // 平台没实现或系统调用炸了：开关退回关，别把界面卡在转圈。
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _targetName = null;
      _resolvedFor = null;
    });
    if (!ok && enabled) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(context.s.calendarDenied)),
      );
    }
  }

  Future<void> _resolveName(String? calendarId) async {
    if (_resolvedFor == (calendarId ?? '') && _targetName != null) return;
    _resolvedFor = calendarId ?? '';
    final calendars = await const SystemCalendar().listCalendars();
    if (!mounted) return;
    String? name;
    if (calendarId == null) {
      name = (await const SystemCalendar().ensureCalendar())?.title;
    } else {
      for (final c in calendars) {
        if (c.id == calendarId) name = c.title;
      }
    }
    if (!mounted) return;
    setState(() => _targetName = name);
  }

  Future<void> _pickCalendar(String? current) async {
    final calendars = (await const SystemCalendar().listCalendars())
        .where((c) => c.writable)
        .toList();
    if (!mounted) return;
    if (calendars.isEmpty) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(context.s.calendarDenied)),
      );
      return;
    }
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => _CalendarPickerDialog(
        calendars: calendars,
        current: current,
      ),
    );
    if (picked == null || picked == current) return;
    await ref.read(accountActionsProvider).setCalendarTarget(picked);
    if (!mounted) return;
    setState(() {
      _targetName = null;
      _resolvedFor = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final enabled = settings?.calendarSync ?? false;
    final calendarId = settings?.calendarId;
    if (enabled) _resolveName(calendarId);

    if (!SystemCalendar.supported) {
      return DeckGroup(
        label: context.s.calendarSection,
        hint: context.s.settingsGroupCalendar,
        children: [
          DeckRow(
            icon: Icons.event_outlined,
            title: context.s.calendarSyncLabel,
            hint: context.s.calendarUnsupported,
          ),
        ],
      );
    }

    return DeckGroup(
      label: context.s.calendarSection,
      hint: context.s.settingsGroupCalendar,
      children: [
        DeckRow(
          icon: Icons.event_outlined,
          title: context.s.calendarSyncLabel,
          hint: context.s.calendarSyncHint,
          trailing: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Switch.adaptive(value: enabled, onChanged: _toggle),
        ),
        if (enabled)
          DeckRow(
            icon: Icons.calendar_month_outlined,
            title: context.s.calendarTargetLabel,
            hint: context.s.calendarTargetHint,
            chevron: true,
            trailing: Text(
              _targetName ?? context.s.calendarTargetDefault,
              style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
            ),
            onTap: () => _pickCalendar(calendarId),
          ),
        if (enabled)
          DeckRow(
            icon: Icons.sync_outlined,
            title: context.s.calendarSyncNow,
            chevron: true,
            trailing: _syncing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            onTap: _syncing ? null : _syncNow,
          ),
      ],
    );
  }

  bool _syncing = false;

  /// 手动对一次账：先写（Deck → 日历），再读回（日历 → Deck）。
  Future<void> _syncNow() async {
    setState(() => _syncing = true);
    try {
      await ref.read(calendarSyncProvider).syncAll();
    } catch (_) {
      // 同步失败不弹错误，界面上开关仍是开的，下次启动会再对一次。
    }
    if (!mounted) return;
    setState(() => _syncing = false);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(context.s.calendarSynced)),
    );
  }
}

/// 单选一个目标日历。跟设计稿 08 帧的单选弹窗同一套结构：一行一个选项，
/// 选中行前面打勾，底部只有一个「取消」。
class _CalendarPickerDialog extends StatelessWidget {
  const _CalendarPickerDialog({required this.calendars, this.current});

  final List<SystemCalendarTarget> calendars;
  final String? current;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: DeckPalette.surface,
      title: Text(
        context.s.calendarPickTitle,
        style: DeckText.label(color: DeckPalette.text, weight: FontWeight.w600),
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final c in calendars)
              _PickerRow(
                title: c.title,
                source: c.source,
                selected: c.id == current,
                onTap: () => Navigator.of(context).pop(c.id),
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

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.title,
    required this.source,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String source;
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
                    if (source.isNotEmpty)
                      Text(
                        source,
                        maxLines: 1,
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
