// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'pomodoro_store.dart';

/// 统计页的时间范围。
enum PomoRange { week, month, all }

/// 关联任务维度的聚合行。
class PomoTaskTotal {
  const PomoTaskTotal({
    required this.title,
    required this.focusSeconds,
    required this.count,
    this.cardId,
    this.boardName,
  });

  final String title;
  final int focusSeconds;
  final int count;
  final int? cardId;
  final String? boardName;
}

/// 一段范围内的专注聚合结果。
class PomoStats {
  const PomoStats({
    this.focusCount = 0,
    this.focusSeconds = 0,
    this.activeDays = 0,
    this.streakDays = 0,
    this.daily = const [],
    this.tasks = const [],
  });

  /// 完成的番茄个数（只算 completed 的专注阶段）。
  final int focusCount;

  /// 专注总秒数。
  final int focusSeconds;

  /// 范围内有完成番茄的天数。
  final int activeDays;

  /// 截至今天（或昨天）的连续专注天数。
  final int streakDays;

  /// 按天的专注秒数，横轴用；调用方给多少天就有多少个槽位。
  final List<MapEntry<DateTime, int>> daily;

  /// 关联任务排行，按专注时长降序。
  final List<PomoTaskTotal> tasks;

  /// 日均专注分钟数（按范围内的自然天数，至少按 1 天，避免「全部」时除零）。
  int get averageMinutes => focusSeconds <= 0
      ? 0
      : (focusSeconds / 60 / (daily.isEmpty ? 1 : daily.length)).round();
}

/// 把记录列表聚合成统计。
///
/// 纯函数、不碰数据库和当前时间以外的东西，方便单测。[days] 为 null 时
/// 不补空槽（「全部」范围），[anchor] 是「今天」的日期（一般传 now）。
PomoStats aggregatePomodoro(
  List<PomodoroSession> sessions, {
  DateTime? anchor,
  int? days,
}) {
  final now = anchor ?? DateTime.now();
  DateTime dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

  final completed = sessions.where((s) => s.isCompletedFocus).toList();

  final byDay = <DateTime, int>{};
  final taskSeconds = <String, int>{};
  final taskCount = <String, int>{};
  final taskMeta = <String, PomoTaskTotal>{};

  for (final s in completed) {
    final day = dateOnly(
      DateTime.fromMillisecondsSinceEpoch(s.startedAt).toLocal(),
    );
    byDay[day] = (byDay[day] ?? 0) + s.actualSeconds;

    final card = s.card;
    // 没关联卡片的番茄统一归到「未关联任务」桶，key 与卡片 id 区分开。
    final key = card == null
        ? '__none__'
        : 'c${card.boardId ?? 0}:${card.cardId}';
    taskSeconds[key] = (taskSeconds[key] ?? 0) + s.actualSeconds;
    taskCount[key] = (taskCount[key] ?? 0) + 1;
    taskMeta[key] ??= PomoTaskTotal(
      title: card?.cardTitle ?? '',
      focusSeconds: 0,
      count: 0,
      cardId: card?.cardId,
      boardName: card?.boardName,
    );
    // PomoTaskTotal 是不可变的，用累加值重建一次。
    final prev = taskMeta[key]!;
    taskMeta[key] = PomoTaskTotal(
      title: prev.title,
      focusSeconds: taskSeconds[key]!,
      count: taskCount[key]!,
      cardId: prev.cardId,
      boardName: prev.boardName,
    );
  }

  // 连续天数：今天还没专注时允许从昨天起算，否则早上会显示断签。
  var streak = 0;
  var cursor = dateOnly(now);
  if (!byDay.containsKey(cursor)) {
    cursor = cursor.subtract(const Duration(days: 1));
  }
  while (byDay.containsKey(cursor)) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }

  List<MapEntry<DateTime, int>> daily;
  if (days != null && days > 0) {
    final start = dateOnly(now).subtract(Duration(days: days - 1));
    daily = List.generate(days, (i) {
      final d = start.add(Duration(days: i));
      return MapEntry(d, byDay[d] ?? 0);
    });
  } else {
    final keys = byDay.keys.toList()..sort();
    daily = keys.map((d) => MapEntry(d, byDay[d]!)).toList();
  }

  final tasks = taskMeta.values.toList()
    ..sort((a, b) => b.focusSeconds.compareTo(a.focusSeconds));

  return PomoStats(
    focusCount: completed.length,
    focusSeconds: completed.fold<int>(0, (sum, s) => sum + s.actualSeconds),
    activeDays: byDay.length,
    streakDays: streak,
    daily: daily,
    tasks: tasks,
  );
}

/// 某范围对应的起始时刻（本地时区零点）。`all` 返回 null（不加时间下界）。
DateTime? rangeStart(PomoRange range, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final today = DateTime(n.year, n.month, n.day);
  return switch (range) {
    PomoRange.week => today.subtract(const Duration(days: 6)),
    PomoRange.month => DateTime(n.year, n.month, 1),
    PomoRange.all => null,
  };
}

/// 范围需要补的天数槽位；`all` 不补槽。
int? rangeDays(PomoRange range, {DateTime? now}) {
  final n = now ?? DateTime.now();
  return switch (range) {
    PomoRange.week => 7,
    PomoRange.month => DateTime(n.year, n.month + 1, 0).day,
    PomoRange.all => null,
  };
}
