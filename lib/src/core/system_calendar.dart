// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';

/// 系统里的一个可写日历。
class SystemCalendarTarget {
  const SystemCalendarTarget({
    required this.id,
    required this.title,
    this.source = '',
    this.writable = true,
  });

  final String id;
  final String title;
  final String source;
  final bool writable;

  static SystemCalendarTarget? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString();
    if (id == null || id.isEmpty) return null;
    return SystemCalendarTarget(
      id: id,
      title: raw['title']?.toString() ?? '',
      source: raw['source']?.toString() ?? '',
      writable: raw['writable'] as bool? ?? true,
    );
  }
}

/// 往系统日历写一条日程要的字段。
class SystemCalendarEvent {
  const SystemCalendarEvent({
    this.eventId,
    required this.title,
    required this.start,
    this.allDay = false,
    this.notes,
    this.url,
    this.calendarId,
  });

  final String? eventId;
  final String title;
  final DateTime start;
  final bool allDay;
  final String? notes;
  final String? url;
  final String? calendarId;
}

/// 从系统日历读回来的一条日程现状，用来判断用户在日历里改了什么。
class SystemCalendarEventState {
  const SystemCalendarEventState({
    required this.eventId,
    required this.title,
    required this.start,
    required this.allDay,
    this.modifiedMs = 0,
    this.calendarId = '',
  });

  final String eventId;
  final String title;
  final DateTime start;
  final bool allDay;

  /// 系统记录的「最后修改时间」（毫秒）。我们写完后拿它当基线。
  final int modifiedMs;
  final String calendarId;

  static SystemCalendarEventState? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['eventId']?.toString();
    if (id == null || id.isEmpty) return null;
    final startMs = (raw['startMs'] as num?)?.toInt();
    if (startMs == null) return null;
    return SystemCalendarEventState(
      eventId: id,
      title: raw['title']?.toString() ?? '',
      // 卡片到期日全链路都是「本地时刻」，这里也按本地还原，写回时 toUtc 才对得上。
      start: DateTime.fromMillisecondsSinceEpoch(startMs),
      allDay: raw['allDay'] as bool? ?? false,
      modifiedMs: (raw['modifiedMs'] as num?)?.toInt() ?? 0,
      calendarId: raw['calendarId']?.toString() ?? '',
    );
  }
}

/// 系统日历的薄封装：只管读写，不掺业务。
///
/// 原生侧 macOS 走 EventKit（`macos/Runner/DeckCalendar.swift`），Android 走
/// CalendarContract（`DeckCalendarChannel.kt`），两边同名方法、同套参数。
class SystemCalendar {
  const SystemCalendar([this._channel = const MethodChannel('deck/calendar')]);

  final MethodChannel _channel;

  /// 只有 macOS / Android 有原生实现，别的平台调用会抛 MissingPluginException。
  static bool get supported => Platform.isMacOS || Platform.isAndroid;

  /// 申请并返回是否拿到日历权限。用户拒绝时返回 false，不抛异常。
  Future<bool> ensureAccess() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('ensureAccess') ?? false;
    } catch (_) {
      // 通道缺失（平台没实现）和权限异常都当作不可用，别把界面卡在加载态。
      return false;
    }
  }

  /// 本应用用的日历：有就返回，没有就建一个本地的。没权限时返回 null。
  Future<SystemCalendarTarget?> ensureCalendar() async {
    if (!supported) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('ensureCalendar');
      return SystemCalendarTarget.fromMap(raw);
    } catch (_) {
      return null;
    }
  }

  Future<List<SystemCalendarTarget>> listCalendars() async {
    if (!supported) return const [];
    try {
      final raw = await _channel.invokeListMethod<Object?>('listCalendars');
      return [
        for (final item in raw ?? const [])
          if (SystemCalendarTarget.fromMap(item) case final target?) target,
      ];
    } catch (_) {
      return const [];
    }
  }

  /// 有 eventId 就改那条，没有就新建。返回事件 id；失败返回 null。
  Future<String?> upsertEvent(SystemCalendarEvent event) async {
    if (!supported) return null;
    try {
      final id = await _channel.invokeMethod<String>('upsertEvent', {
        if (event.eventId != null) 'eventId': event.eventId,
        if (event.calendarId != null) 'calendarId': event.calendarId,
        'title': event.title,
        if (event.notes != null) 'notes': event.notes,
        if (event.url != null) 'url': event.url,
        'startMs': event.start.millisecondsSinceEpoch,
        'allDay': event.allDay,
      });
      return (id == null || id.isEmpty) ? null : id;
    } catch (_) {
      return null;
    }
  }

  /// 按 id 读回日程现状。日历里已经不存在的 id 不会出现在结果里，
  /// 调用方据此判断「用户在日历里删掉了」。
  ///
  /// 返回 null 表示这次读不到（没权限 / 通道缺失 / 异常）——这时必须跳过对账，
  /// 否则会把「读失败」误判成「日程被删光」。
  Future<Map<String, SystemCalendarEventState>?> readEvents(
    List<String> eventIds,
  ) async {
    if (!supported || eventIds.isEmpty) return null;
    try {
      final raw = await _channel.invokeListMethod<Object?>('readEvents', {
        'eventIds': eventIds,
      });
      final result = <String, SystemCalendarEventState>{};
      for (final item in raw ?? const []) {
        final state = SystemCalendarEventState.fromMap(item);
        if (state != null) result[state.eventId] = state;
      }
      return result;
    } catch (_) {
      return null;
    }
  }

  /// 删一条。事件已经不在日历里也算成功。
  Future<bool> deleteEvent(String eventId) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('deleteEvent', {'eventId': eventId}) ?? false;
    } catch (_) {
      // 通道缺失（平台没实现）和权限异常都当作不可用，别把界面卡在加载态。
      return false;
    }
  }
}
