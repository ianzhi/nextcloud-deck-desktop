// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

/// 一张卡片和系统日历里一条日程的绑定关系，以及「上次同步时两边长什么样」。
///
/// 双向同步靠这份基线判断谁改了：卡片现在的到期日/标题和这里不一样 = Deck 侧改过；
/// 日程的 `lastModified` 比 [eventModifiedMs] 新 = 日历侧改过。
class CalendarLink {
  const CalendarLink({
    required this.eventId,
    this.dueMs,
    this.title = '',
    this.cardModified = 0,
    this.eventModifiedMs = 0,
  });

  final String eventId;

  /// 上次同步时卡片的到期日（UTC 毫秒）。null 表示当时没有到期日。
  final int? dueMs;

  final String title;

  /// 上次同步时卡片的 `lastModified`（服务端乐观锁字段），拿来当日历冲突的时间戳。
  final int cardModified;

  /// 上次同步时日程的修改时间（毫秒），之后再有变化就是用户在日历里改的。
  final int eventModifiedMs;

  CalendarLink copyWith({
    String? eventId,
    int? dueMs,
    bool clearDue = false,
    String? title,
    int? cardModified,
    int? eventModifiedMs,
  }) {
    return CalendarLink(
      eventId: eventId ?? this.eventId,
      dueMs: clearDue ? null : (dueMs ?? this.dueMs),
      title: title ?? this.title,
      cardModified: cardModified ?? this.cardModified,
      eventModifiedMs: eventModifiedMs ?? this.eventModifiedMs,
    );
  }

  Map<String, Object?> toJson() => {
        'eventId': eventId,
        if (dueMs != null) 'dueMs': dueMs,
        if (title.isNotEmpty) 'title': title,
        if (cardModified != 0) 'cardModified': cardModified,
        if (eventModifiedMs != 0) 'eventModifiedMs': eventModifiedMs,
      };

  /// 兼容最早只存了一个事件 id 字符串的老数据。
  static CalendarLink? fromJson(Object? raw) {
    if (raw is String) {
      return raw.isEmpty ? null : CalendarLink(eventId: raw);
    }
    if (raw is! Map) return null;
    final eventId = raw['eventId']?.toString() ?? '';
    if (eventId.isEmpty) return null;
    return CalendarLink(
      eventId: eventId,
      dueMs: (raw['dueMs'] as num?)?.toInt(),
      title: raw['title']?.toString() ?? '',
      cardModified: (raw['cardModified'] as num?)?.toInt() ?? 0,
      eventModifiedMs: (raw['eventModifiedMs'] as num?)?.toInt() ?? 0,
    );
  }

  static Map<int, CalendarLink> decodeAll(Object? raw) {
    final map = <int, CalendarLink>{};
    if (raw is! Map) return map;
    raw.forEach((key, value) {
      final id = int.tryParse(key.toString());
      final link = CalendarLink.fromJson(value);
      if (id != null && link != null) map[id] = link;
    });
    return map;
  }

  static String encodeAll(Map<int, CalendarLink> links) => jsonEncode(
        links.map((k, v) => MapEntry(k.toString(), v.toJson())),
      );
}
