// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/pomodoro_stats.dart';
import 'package:flutter_nc_deck/src/core/pomodoro_store.dart';
import 'package:flutter_nc_deck/src/providers/core.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_controller.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_settings.dart';

/// 设备级番茄钟历史库（独立文件，不随账号切换 / 清缓存变化）。
final pomodoroStoreProvider = Provider<PomodoroStore>((ref) {
  final store = PomodoroStore();
  ref.onDispose(store.close);
  return store;
});

/// 计时状态机。应用级单例：切面板、进后台都保持同一个计时。
final pomodoroControllerProvider =
    StateNotifierProvider<PomodoroController, PomoTimerState>((ref) {
  final controller = PomodoroController(
    ref,
    store: ref.watch(pomodoroStoreProvider),
  );
  // 设置先加载（设备 id、时长、开关），再恢复上次计时；都在首帧之后的微任务里，
  // 不挡界面绘制。
  Future.microtask(() async {
    await ref.read(pomodoroSettingsProvider.notifier).load();
    await controller.boot();
  });
  return controller;
});

String _accountKey(Ref ref) => ref.watch(activeAccountProvider)?.id ?? '';

DateTime _startOfToday() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// 今日统计（专注页底部三格）。写记录后由 revision 触发重查。
final pomodoroTodayProvider = FutureProvider<PomoStats>((ref) async {
  ref.watch(pomodoroRevisionProvider);
  final store = ref.watch(pomodoroStoreProvider);
  final account = _accountKey(ref);
  final start = _startOfToday();
  final sessions = await store.sessionsBetween(
    account,
    start,
    start.add(const Duration(days: 1)),
  );
  return aggregatePomodoro(sessions, days: 1);
});

/// 统计页按范围（周 / 月 / 全部）聚合。
final pomodoroRangeStatsProvider =
    FutureProvider.family<PomoStats, PomoRange>((ref, range) async {
  ref.watch(pomodoroRevisionProvider);
  final store = ref.watch(pomodoroStoreProvider);
  final account = _accountKey(ref);
  final start = rangeStart(range);
  final now = DateTime.now();
  final sessions = start == null
      ? await store.allSessions(account)
      : await store.sessionsBetween(
          account,
          start,
          now.add(const Duration(days: 1)),
        );
  return aggregatePomodoro(
    sessions,
    anchor: now,
    days: rangeDays(range),
  );
});

/// 点番茄通知时 +1，外壳监听后把面板切到番茄钟。
final pomodoroOpenRequestProvider = StateProvider<int>((ref) => 0);

/// 可关联的卡片候选：从本地看板缓存摊平，不额外发网络请求。
///
/// 只保留未归档、未完成的卡（已完成的一般不需要再为它计专注）；标题过滤在
/// 界面侧对这份列表做，避免每个输入字符都重新读一遍库。
final pomodoroCardCandidatesProvider =
    FutureProvider<List<PomoCardRef>>((ref) async {
  final store = ref.watch(localStoreProvider);
  if (store == null) return const [];
  final cached = await store.readBoards();
  final result = <PomoCardRef>[];
  for (final entry in cached?.boards ?? const []) {
    if (entry.archived) continue;
    final detail = await store.readBoard(entry.id);
    final board = detail?.board;
    if (board == null || board.deletedAt != null) continue;
    for (final stack in board.stacks) {
      if (stack.archived) continue;
      for (final card in stack.cards) {
        if (card.archived || card.done != null) continue;
        result.add(PomoCardRef(
          cardId: card.id,
          cardTitle: card.title,
          boardId: board.id,
          stackId: stack.id,
          boardName: board.title,
          stackName: stack.title,
        ));
      }
    }
  }
  return result;
});
