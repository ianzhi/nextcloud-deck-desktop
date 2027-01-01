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

  /// 已完成一次解析的日历 key（`''` 表示默认日历）。成功或失败都只解析一次，
  /// 避免 build 反复打系统日历通道；切换开关 / 改选日历后主动置空再试。
  String? _resolvedKey;

  /// 正在解析的 key，合并同一帧内的重复触发。
  String? _loadingKey;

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
      // 重新开启可能是刚授予权限，清掉已解析结果，让名字再查一次。
      if (enabled) _resolvedKey = null;
      if (!enabled) _targetName = null;
    });
    if (!ok && enabled) {
      context.toastError(context.s.calendarDenied);
    }
  }

  Future<void> _resolveName(String key) async {
    if (!mounted || _loadingKey == key || _resolvedKey == key) return;
    _loadingKey = key;
    String? name;
    try {
      final calendars = await const SystemCalendar().listCalendars();
      if (key.isEmpty) {
        name = (await const SystemCalendar().ensureCalendar())?.title;
      } else {
        for (final c in calendars) {
          if (c.id == key) {
            name = c.title;
            break;
          }
        }
      }
    } catch (_) {
      // 权限被拒或通道异常时 name 留空；仍把该 key 标记为已尝试，
      // 避免每次 build 都重打平台通道。切换开关 / 改选日历会重新解析。
      name = null;
    }
    if (!mounted) return;
    setState(() {
      _targetName = name;
      _resolvedKey = key;
      _loadingKey = null;
    });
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
    // calendarId 已变，key 变化本身会触发解析；这里清掉旧名字避免显示上一个日历。
    setState(() => _targetName = null);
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
    // 名字解析是平台异步调用，不能直接在 build 里发起；放到帧后，且每个
    // 日历 key 只尝试一次（在途 / 已完成都不重复），失败也不随 rebuild 重试。
    if (enabled && SystemCalendar.supported) {
      final key = calendarId ?? '';
      if (_resolvedKey != key && _loadingKey != key) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _resolveName(key));
      }
    }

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
