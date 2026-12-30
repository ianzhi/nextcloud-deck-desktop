// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/system_calendar.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';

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
      context.toastError(context.s.calendarDenied);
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
      context.toastError(context.s.calendarDenied);
      return;
    }
    final picked = await showDeckChoice<String>(
      context: context,
      title: context.s.calendarPickTitle,
      icon: Icons.event_outlined,
      value: current,
      values: [for (final c in calendars) c.id],
      labelOf: (id) => calendars.firstWhere((c) => c.id == id).title,
      hintOf: (id) => calendars.firstWhere((c) => c.id == id).source,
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
    // 系统日历同步只服务于已连接账号的到期卡片；纯本地空间整组隐藏，
    // 也避免 build 期去查系统日历名。
    if (!ref.watch(accountCapabilitiesProvider).calendarSync) {
      return const SizedBox.shrink();
    }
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
    context.toastSuccess(context.s.calendarSynced);
  }
}
