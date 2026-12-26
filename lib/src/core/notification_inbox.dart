// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 应用内的通知列表：把拉回来的服务端通知留在本地，随时能翻。
///
/// 系统通知是一次性的（划掉就没了），而 Nextcloud 的通知在服务器上只留 7 天，
/// 断网、换设备、或者刚把通知划掉，回头就找不到了。这里存一份精简副本：
/// 只留最近 [inboxLimit] 条，已读状态也在本地记，标记已读不打扰服务器。
library;

import 'dart:convert';
import 'package:flutter_nc_deck/src/core/server_notifications.dart';

/// 列表最多留多少条。够翻几天，也不至于把配置撑大。
const int inboxLimit = 100;

/// 列表里的一条：通知本体 + 本地已读标记 + 询问式动作是否已处理。
class InboxEntry {
  const InboxEntry({
    required this.note,
    required this.read,
    this.handled = false,
    this.handledAt,
  });

  final ServerNotification note;
  final bool read;

  /// 询问式动作已经点过（接受 / 拒绝 / 浏览器打开）。
  ///
  /// 服务端处理完会把这条通知撤掉，本地却要留着：一来用户能回看「我批过什么」，
  /// 二来同一组按钮不该一直亮着让人重复点——点过一次就锁上。
  final bool handled;

  /// 处理时间，用来在行里写「已处理 · 3 分钟前」。老数据没有就留空。
  final DateTime? handledAt;

  int get id => note.id;

  /// 是否还等着处理：有动作且还没点过。
  bool get awaitingAction => note.hasActions && !handled;

  InboxEntry asRead() => read ? this : InboxEntry(note: note, read: true);

  InboxEntry asHandled(DateTime at) => InboxEntry(
        note: note,
        read: true,
        handled: true,
        handledAt: handledAt ?? at,
      );

  Map<String, Object?> toJson() => {
        'id': note.id,
        'app': note.app,
        'datetime': note.datetime.toIso8601String(),
        'subject': note.subject,
        'message': note.message,
        if (note.link != null) 'link': note.link,
        if (note.objectType != null) 'object_type': note.objectType,
        if (note.objectId != null) 'object_id': note.objectId,
        if (note.actions.isNotEmpty)
          'actions': [for (final a in note.actions) a.toJson()],
        'read': read,
        if (handled) 'handled': true,
        if (handledAt != null) 'handled_at': handledAt!.toIso8601String(),
      };

  static InboxEntry? fromJson(Map<String, dynamic> json) {
    final note = ServerNotification.fromJson({
      'notification_id': json['id'],
      'app': json['app'],
      'datetime': json['datetime'],
      'subject': json['subject'],
      'message': json['message'],
      'link': json['link'],
      'object_type': json['object_type'],
      'object_id': json['object_id'],
      'actions': json['actions'],
    });
    // 没有 id 的记录没法去重、也没法再被服务器更新，直接扔掉。
    if (note.id <= 0) return null;
    final handledAt = DateTime.tryParse('${json['handled_at'] ?? ''}');
    return InboxEntry(
      note: note,
      read: json['read'] == true,
      handled: json['handled'] == true,
      handledAt: handledAt,
    );
  }
}

/// 把新拉到的通知并进已有列表。
///
/// - 同 id 以新内容为准（服务端可能改了文案），已读状态只要读过就一直算读过；
/// - [markRead] 为真时，新来的没有本地记录的通知按已读落库：首次同步拿到的
///   是历史通知，不该整列表冒红点；
/// - 按 id 从大到小（新的在上），超过 [inboxLimit] 砍掉尾巴。
List<InboxEntry> mergeInbox(
  List<InboxEntry> existing,
  Iterable<ServerNotification> incoming, {
  bool markRead = false,
}) {
  final byId = <int, InboxEntry>{
    for (final entry in existing) entry.id: entry,
  };
  for (final note in incoming) {
    final previous = byId[note.id];
    final read = previous?.read == true || markRead;
    byId[note.id] = InboxEntry(
      note: note,
      read: read,
      // 处理过就一直算处理过：服务端再把同一条推回来也不该重新弹按钮。
      handled: previous?.handled == true,
      handledAt: previous?.handledAt,
    );
  }
  final merged = byId.values.toList()
    ..sort((a, b) => b.id.compareTo(a.id));
  if (merged.length <= inboxLimit) return merged;
  return merged.sublist(0, inboxLimit);
}

/// 没读的条数，给角标用。
int unreadCount(Iterable<InboxEntry> entries) =>
    entries.where((e) => !e.read).length;

/// 还等着用户处理的条数（有动作、还没点过）。已读不算处理完。
int pendingCount(Iterable<InboxEntry> entries) =>
    entries.where((e) => e.awaitingAction).length;

/// 已经读过的老通知，被服务器删掉之后就只剩本地这份，用来当"删除"的接口。
List<InboxEntry> withoutEntry(Iterable<InboxEntry> entries, int id) =>
    entries.where((e) => e.id != id).toList(growable: false);

/// 把列表切成一段段显示用：同一天的通知归一组，组里新的在上。
class InboxDay {
  const InboxDay({required this.day, required this.entries});

  /// 当天 0 点（本地时间）。
  final DateTime day;
  final List<InboxEntry> entries;
}

/// 按天分组，保持传入顺序（调用方已经按时间倒序）。
List<InboxDay> groupByDay(
  Iterable<InboxEntry> entries, {
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final groups = <InboxDay>[];
  DateTime? currentDay;
  var bucket = <InboxEntry>[];
  for (final entry in entries) {
    final t = entry.note.datetime;
    final day = t.year == reference.year &&
            t.month == reference.month &&
            t.day == reference.day
        ? DateTime(reference.year, reference.month, reference.day)
        : DateTime(t.year, t.month, t.day);
    if (currentDay == null || day != currentDay) {
      if (currentDay != null) {
        groups.add(InboxDay(day: currentDay, entries: bucket));
      }
      currentDay = day;
      bucket = <InboxEntry>[];
    }
    bucket.add(entry);
  }
  if (currentDay != null) groups.add(InboxDay(day: currentDay, entries: bucket));
  return groups;
}

/// 落盘格式：一个 JSON 数组，逐条读的时候坏行跳过，不让一条坏数据毁掉整份列表。
String encodeInbox(Iterable<InboxEntry> entries) =>
    jsonEncode(entries.map((e) => e.toJson()).toList(growable: false));

List<InboxEntry> decodeInbox(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    final result = <InboxEntry>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final entry = InboxEntry.fromJson(item.cast<String, dynamic>());
      if (entry != null) result.add(entry);
    }
    result.sort((a, b) => b.id.compareTo(a.id));
    if (result.length > inboxLimit) return result.sublist(0, inboxLimit);
    return result;
  } catch (_) {
    return const [];
  }
}
