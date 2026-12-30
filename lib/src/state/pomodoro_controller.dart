// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/pomodoro_store.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'pomodoro_settings.dart';
import 'pomodoro_sync.dart';

/// 番茄钟当前所处的阶段。空闲（没开始过 / 已停止）也归在 [focus] 的待开始态，
/// 不单独造一个 idle 枚举——分段控件永远有一个选中项，空闲时选中「专注」。
enum PomoPhase { focus, shortBreak, longBreak }

/// 计时状态。
///
/// 运行中只认 [endsAt] 这个绝对截止时刻，[remainingMs] 只是最近一次 tick
/// 算出来给界面显示的；暂停时 [endsAt] 为 null，剩余时间冻结在 [remainingMs]。
class PomoTimerState {
  const PomoTimerState({
    this.phase = PomoPhase.focus,
    this.running = false,
    this.totalSeconds = 25 * 60,
    this.remainingMs = 25 * 60 * 1000,
    this.cycleCompleted = 0,
    this.focusIndex = 1,
    this.card,
    this.accountKey = '',
    this.endsAt,
    this.periodStartedAt,
    this.booted = false,
  });

  final PomoPhase phase;
  final bool running;

  /// 当前阶段总时长（秒）。
  final int totalSeconds;

  /// 剩余毫秒（暂停时是冻结值，运行中由 tick 按 [endsAt] 刷新）。
  final int remainingMs;

  /// 本轮循环里已经完成的专注数（达到 longEvery 后进入长休，长休结束归零）。
  final int cycleCompleted;

  /// 界面上显示的「第 N 个番茄」。长休期间等于刚完成的那个序号。
  final int focusIndex;

  /// 当前关联的卡片快照；null = 不关联。
  final PomoCardRef? card;

  /// 本条计时归属的账号（开始时捕获，切账号不改写）。
  final String accountKey;

  /// 运行中的绝对截止时刻；暂停 / 待开始时为 null。
  final DateTime? endsAt;

  /// 当前这一段（含暂停前）第一次开始的时刻，落库用。
  final DateTime? periodStartedAt;

  /// 启动恢复是否已经跑过，避免界面在默认态和恢复态之间闪一次。
  final bool booted;

  bool get isBreak => phase != PomoPhase.focus;

  /// 0~1 的已进行比例，给圆环用。
  double get progress {
    if (totalSeconds <= 0) return 0;
    final totalMs = totalSeconds * 1000;
    return (1 - remainingMs / totalMs).clamp(0.0, 1.0);
  }

  /// 向上取整的剩余秒数（24:59 而不是 25:00 停留一秒）。
  int get remainingSeconds =>
      (remainingMs / 1000).ceil().clamp(0, totalSeconds);

  PomoTimerState copyWith({
    PomoPhase? phase,
    bool? running,
    int? totalSeconds,
    int? remainingMs,
    int? cycleCompleted,
    int? focusIndex,
    PomoCardRef? card,
    bool clearCard = false,
    String? accountKey,
    DateTime? endsAt,
    bool clearEndsAt = false,
    DateTime? periodStartedAt,
    bool clearStartedAt = false,
    bool? booted,
  }) =>
      PomoTimerState(
        phase: phase ?? this.phase,
        running: running ?? this.running,
        totalSeconds: totalSeconds ?? this.totalSeconds,
        remainingMs: remainingMs ?? this.remainingMs,
        cycleCompleted: cycleCompleted ?? this.cycleCompleted,
        focusIndex: focusIndex ?? this.focusIndex,
        card: clearCard ? null : (card ?? this.card),
        accountKey: accountKey ?? this.accountKey,
        endsAt: clearEndsAt ? null : (endsAt ?? this.endsAt),
        periodStartedAt:
            clearStartedAt ? null : (periodStartedAt ?? this.periodStartedAt),
        booted: booted ?? this.booted,
      );
}

/// 历史记录版本号：每次写入 / 删除 / 同步状态变化后 +1，统计 provider 据此重查。
final pomodoroRevisionProvider = StateProvider<int>((ref) => 0);

/// 番茄钟计时状态机。
///
/// 设计要点：
/// - 用绝对截止时间而不是每秒累减，休眠、改系统时间、Timer 漂移都不会让时长失真；
/// - 只有状态转换（开始/暂停/继续/跳过/停止/换阶段/关联卡片）才落盘，
///   tick 只改内存，避免每秒写一次库；
/// - 阶段结束写一条 [PomodoroSession]，统计只认 `completed` 的专注；
/// - 系统通知走独立 id，暂停/跳过/停止时撤销，重启后按截止时间恢复或补结算。
class PomodoroController extends StateNotifier<PomoTimerState> {
  PomodoroController(this._ref, {PomodoroStore? store})
      : _store = store ?? PomodoroStore(),
        super(const PomoTimerState()) {
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    _ref.listen<PomodoroSettings>(pomodoroSettingsProvider, (prev, next) {
      // 关闭功能：先撤销结束通知并暂停（保留进度，不写中断记录），
      // 界面入口由各 widget 自行按 enabled 隐藏。
      if (prev?.enabled == true && !next.enabled) {
        unawaited(pause());
        return;
      }
      if (!next.enabled) return;
      // 设置里改了时长：只在当前段还没开始（也没在暂停中途）时即时刷新圆环；
      // 正在跑或暂停中的段保持原计划时长，避免改动把进行中的番茄截断。
      if (!state.booted || state.running || state.periodStartedAt != null) {
        return;
      }
      final duration = _durationFor(state.phase, next);
      if (state.totalSeconds != duration) {
        state = state.copyWith(
          totalSeconds: duration,
          remainingMs: duration * 1000,
        );
        unawaited(_persist());
      }
    });
  }

  final Ref _ref;
  final PomodoroStore _store;
  Timer? _ticker;
  bool _finishing = false;

  static const _runtimeKey = 'pomodoro.runtime.v1';

  PomodoroSettings get _settings => _ref.read(pomodoroSettingsProvider);

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  int _durationFor(PomoPhase phase, PomodoroSettings s) => switch (phase) {
        PomoPhase.focus => s.focusMinutes * 60,
        PomoPhase.shortBreak => s.shortBreakMinutes * 60,
        PomoPhase.longBreak => s.longBreakMinutes * 60,
      };

  // ------------------------------------------------------------- 启动恢复

  /// 设置加载完后由 provider 调一次：读 runtime，恢复运行 / 暂停 / 补结算。
  Future<void> boot() async {
    if (state.booted) return;
    final settings = _settings;
    // 功能关闭时不恢复上次运行、不补结算、不排通知，只给一个静态初始态。
    if (!settings.enabled) {
      state = state.copyWith(
        totalSeconds: settings.focusMinutes * 60,
        remainingMs: settings.focusMinutes * 60 * 1000,
        accountKey: _currentAccount(),
        booted: true,
      );
      return;
    }
    final raw = await _store.readMeta(_runtimeKey);
    if (raw == null || raw.isEmpty) {
      state = state.copyWith(
        totalSeconds: settings.focusMinutes * 60,
        remainingMs: settings.focusMinutes * 60 * 1000,
        accountKey: _currentAccount(),
        booted: true,
      );
      return;
    }
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final phase = PomoPhase.values[(json['phase'] as num?)?.toInt() ?? 0];
      final total = (json['total'] as num?)?.toInt() ??
          _durationFor(phase, settings);
      final cycle = (json['cycle'] as num?)?.toInt() ?? 0;
      final index = (json['index'] as num?)?.toInt() ?? 1;
      final account = json['account'] as String? ?? _currentAccount();
      final card = PomoCardRef.fromRuntimeJson(
        (json['card'] as Map?)?.cast<String, dynamic>(),
      );
      final startedMs = (json['startedAt'] as num?)?.toInt();
      final startedAt =
          startedMs == null ? null : DateTime.fromMillisecondsSinceEpoch(startedMs);
      final running = json['running'] == true;
      final endsMs = (json['endsAt'] as num?)?.toInt();
      final remainingMs = (json['remainingMs'] as num?)?.toInt() ?? total * 1000;

      if (running && endsMs != null) {
        final endsAt = DateTime.fromMillisecondsSinceEpoch(endsMs);
        final now = DateTime.now();
        if (!endsAt.isAfter(now)) {
          // 应用是在阶段结束后才被重新打开：按自然完成补一条，但不自动连锁
          // 启动下一阶段（用户不在场，不该替他连续跑休息/专注）。
          state = PomoTimerState(
            phase: phase,
            running: true,
            totalSeconds: total,
            remainingMs: 0,
            cycleCompleted: cycle,
            focusIndex: index,
            card: card,
            accountKey: account,
            endsAt: endsAt,
            periodStartedAt: startedAt,
            booted: true,
          );
          await _completeNatural(autoAdvance: false);
          return;
        }
        state = PomoTimerState(
          phase: phase,
          running: true,
          totalSeconds: total,
          remainingMs: endsAt.difference(now).inMilliseconds,
          cycleCompleted: cycle,
          focusIndex: index,
          card: card,
          accountKey: account,
          endsAt: endsAt,
          periodStartedAt: startedAt,
          booted: true,
        );
        await _scheduleEndNotification(phase, endsAt);
        return;
      }

      state = PomoTimerState(
        phase: phase,
        running: false,
        totalSeconds: total,
        remainingMs: remainingMs.clamp(0, total * 1000),
        cycleCompleted: cycle,
        focusIndex: index,
        card: card,
        accountKey: account,
        periodStartedAt: startedAt,
        booted: true,
      );
    } catch (e) {
      DeckLog.instance.warn('pomo', 'runtime 恢复失败，回到初始态：$e');
      state = state.copyWith(booted: true, accountKey: _currentAccount());
    }
  }

  String _currentAccount() =>
      _ref.read(activeAccountProvider)?.id ?? state.accountKey;

  // ------------------------------------------------------------- 操作

  /// 主按钮：开始 / 暂停 / 继续。
  Future<void> toggle() async {
    if (!state.booted) return;
    if (state.running) {
      await pause();
    } else {
      await resume();
    }
  }

  /// 从待开始态（或暂停态）启动 / 继续当前阶段。
  Future<void> resume() async {
    if (state.running) return;
    // 总开关关闭后，任何残留入口（托盘回调 / 自动流转 / 通知动作）都不能
    // 让计时器重新跑起来；正常 UI 已全部隐藏。
    if (!_settings.enabled) return;
    final s = _settings;
    var total = state.totalSeconds;
    var remaining = state.remainingMs;
    var phase = state.phase;
    // 停止后 remaining 可能等于完整时长；兜底用设置里的时长，防止配置改短后越界。
    final configured = _durationFor(phase, s) * 1000;
    if (remaining <= 0 || remaining > configured) {
      total = _durationFor(phase, s);
      remaining = total * 1000;
    }
    final now = DateTime.now();
    final endsAt = now.add(Duration(milliseconds: remaining));
    // 暂停后继续保留第一次开始的时刻（仅作记录的开始时间）；剩余时长已经
    // 把暂停的时间扣除，actual 按 total - remaining 算，不会把暂停计成专注。
    final startedAt = state.periodStartedAt ?? now;
    state = state.copyWith(
      running: true,
      totalSeconds: total,
      remainingMs: remaining,
      endsAt: endsAt,
      periodStartedAt: startedAt,
      accountKey: _currentAccount(),
    );
    await _persist();
    await _scheduleEndNotification(phase, endsAt);
  }

  Future<void> pause() async {
    if (!state.running || state.endsAt == null) return;
    final left = state.endsAt!.difference(DateTime.now()).inMilliseconds;
    state = state.copyWith(
      running: false,
      remainingMs: left.clamp(0, state.totalSeconds * 1000),
      clearEndsAt: true,
    );
    await _persist();
    await _cancelNotification();
  }

  /// 重置当前阶段到完整时长并暂停；丢弃本段进度，不写记录。
  Future<void> reset() async {
    await _cancelNotification();
    final total = _durationFor(state.phase, _settings);
    state = state.copyWith(
      running: false,
      totalSeconds: total,
      remainingMs: total * 1000,
      clearEndsAt: true,
      clearStartedAt: true,
    );
    await _persist();
  }

  /// 停止并回到「专注」待开始态；已经进行了一段时间的专注记一条 stopped。
  Future<void> stop() async {
    await _cancelNotification();
    await _recordInterrupted(PomoStatus.stopped);
    final total = _durationFor(PomoPhase.focus, _settings);
    state = state.copyWith(
      phase: PomoPhase.focus,
      running: false,
      totalSeconds: total,
      remainingMs: total * 1000,
      cycleCompleted: 0,
      focusIndex: 1,
      clearEndsAt: true,
      clearStartedAt: true,
    );
    await _persist();
  }

  /// 跳过当前阶段：记一条 skipped（不计入完成统计），进入下一阶段待开始态，
  /// 不自动运行——跳过通常意味着用户想自己决定下一步。
  Future<void> skip() async {
    await _cancelNotification();
    await _recordInterrupted(PomoStatus.skipped);
    final next = _nextPhaseAfter(state.phase, completedFocus: false);
    final total = _durationFor(next.phase, _settings);
    state = state.copyWith(
      phase: next.phase,
      running: false,
      totalSeconds: total,
      remainingMs: total * 1000,
      cycleCompleted: next.cycle,
      focusIndex: next.index,
      clearEndsAt: true,
      clearStartedAt: true,
    );
    await _persist();
  }

  /// 手动切换分段（专注 / 短休 / 长休）。切换会中断当前阶段；不足 30 秒的
  /// 碎片不写记录，避免只是点着试就产生一堆 stopped 行。
  Future<void> selectPhase(PomoPhase phase) async {
    if (phase == state.phase) {
      await reset();
      return;
    }
    await _cancelNotification();
    await _recordInterrupted(PomoStatus.stopped);
    final total = _durationFor(phase, _settings);
    final index = phase == PomoPhase.focus
        ? state.cycleCompleted + 1
        : state.focusIndex;
    state = state.copyWith(
      phase: phase,
      running: false,
      totalSeconds: total,
      remainingMs: total * 1000,
      focusIndex: index.clamp(1, _settings.longEvery),
      clearEndsAt: true,
      clearStartedAt: true,
    );
    await _persist();
  }

  /// 关联 / 更换卡片；传 null 表示不关联。计时中也可以改，完成时取最新快照。
  Future<void> setCard(PomoCardRef? card) async {
    state = state.copyWith(card: card, clearCard: card == null);
    await _persist();
  }

  // ------------------------------------------------------------- 完成流转

  void _tick() {
    if (!state.running || state.endsAt == null || _finishing) return;
    final left = state.endsAt!.difference(DateTime.now()).inMilliseconds;
    if (left > 0) {
      state = state.copyWith(remainingMs: left);
      return;
    }
    // 到点：先把剩余归零，再异步结算（落库 / 通知 / 自动流转）。
    state = state.copyWith(remainingMs: 0);
    unawaited(_completeNatural(autoAdvance: true));
  }

  /// 自然走完一个阶段。[autoAdvance] 为 false 时（启动补结算）只进入下一阶段
  /// 的待开始态，不自动开跑。
  Future<void> _completeNatural({required bool autoAdvance}) async {
    if (_finishing) return;
    _finishing = true;
    try {
      final phase = state.phase;
      final planned = state.totalSeconds;
      final startedAt = state.periodStartedAt ??
          DateTime.now().subtract(Duration(seconds: planned));
      await _writeSession(
        kind: _kindOf(phase),
        status: PomoStatus.completed,
        plannedSeconds: planned,
        actualSeconds: planned,
        startedAt: startedAt,
        endedAt: DateTime.now(),
        index: state.focusIndex,
      );

      var nextPhase = phase;
      var nextCycle = state.cycleCompleted;
      var nextIndex = state.focusIndex;
      var shouldAutoStart = false;

      if (phase == PomoPhase.focus) {
        nextCycle = state.cycleCompleted + 1;
        final isLong = nextCycle % _settings.longEvery == 0;
        nextPhase =
            isLong ? PomoPhase.longBreak : PomoPhase.shortBreak;
        nextIndex = nextCycle;
        shouldAutoStart = autoAdvance && _settings.autoStartBreak;
      } else {
        if (phase == PomoPhase.longBreak) nextCycle = 0;
        nextPhase = PomoPhase.focus;
        nextIndex = nextCycle + 1;
        shouldAutoStart = autoAdvance && _settings.autoStartFocus;
      }

      final total = _durationFor(nextPhase, _settings);
      state = state.copyWith(
        phase: nextPhase,
        running: false,
        totalSeconds: total,
        remainingMs: total * 1000,
        cycleCompleted: nextCycle,
        focusIndex: nextIndex.clamp(1, _settings.longEvery),
        clearEndsAt: true,
        clearStartedAt: true,
      );
      await _persist();
      _bumpRevision();

      if (shouldAutoStart) {
        await resume();
      }
    } finally {
      _finishing = false;
    }
  }

  /// 中断（跳过 / 停止 / 切换）时补一条记录。不足 30 秒视为误触，不写。
  Future<void> _recordInterrupted(String status) async {
    if (state.periodStartedAt == null) return;
    final elapsedMs = _elapsedMsNow();
    if (elapsedMs < 30 * 1000) return;
    await _writeSession(
      kind: _kindOf(state.phase),
      status: status,
      plannedSeconds: state.totalSeconds,
      actualSeconds: (elapsedMs / 1000).round(),
      startedAt: state.periodStartedAt!,
      endedAt: DateTime.now(),
      index: state.focusIndex,
    );
    _bumpRevision();
  }

  int _elapsedMsNow() {
    if (state.running && state.endsAt != null) {
      return state.totalSeconds * 1000 -
          state.endsAt!.difference(DateTime.now()).inMilliseconds;
    }
    return state.totalSeconds * 1000 - state.remainingMs;
  }

  ({PomoPhase phase, int cycle, int index}) _nextPhaseAfter(
    PomoPhase current, {
    required bool completedFocus,
  }) {
    if (current == PomoPhase.focus) {
      final cycle =
          state.cycleCompleted + (completedFocus ? 1 : 0);
      final isLong = cycle > 0 && cycle % _settings.longEvery == 0;
      return (
        phase: isLong ? PomoPhase.longBreak : PomoPhase.shortBreak,
        cycle: cycle,
        index: state.focusIndex,
      );
    }
    if (current == PomoPhase.longBreak) {
      return (
        phase: PomoPhase.focus,
        cycle: 0,
        index: 1,
      );
    }
    return (
      phase: PomoPhase.focus,
      cycle: state.cycleCompleted,
      index: state.cycleCompleted + 1,
    );
  }

  String _kindOf(PomoPhase p) => switch (p) {
        PomoPhase.focus => PomoKind.focus,
        PomoPhase.shortBreak => PomoKind.shortBreak,
        PomoPhase.longBreak => PomoKind.longBreak,
      };

  // ------------------------------------------------------------- 落库 / 通知

  Future<void> _writeSession({
    required String kind,
    required String status,
    required int plannedSeconds,
    required int actualSeconds,
    required DateTime startedAt,
    required DateTime endedAt,
    required int index,
  }) async {
    try {
      final deviceId =
          _settings.deviceId.isEmpty ? 'unknown' : _settings.deviceId;
      final now = DateTime.now().millisecondsSinceEpoch;
      final session = PomodoroSession(
        id: PomodoroStore.newId(deviceId),
        accountKey: state.accountKey.isEmpty
            ? _currentAccount()
            : state.accountKey,
        kind: kind,
        plannedSeconds: plannedSeconds,
        actualSeconds: actualSeconds,
        status: status,
        startedAt: startedAt.toUtc().millisecondsSinceEpoch,
        endedAt: endedAt.toUtc().millisecondsSinceEpoch,
        pomodoroIndex: index,
        card: state.card,
        deviceId: deviceId,
        createdAt: now,
        updatedAt: now,
      );
      await _store.upsertSession(session);
      // 开了网盘同步时，落库后静默排队同步；失败不影响计时与本地记录。
      if (_settings.syncEnabled) {
        try {
          _ref.read(pomodoroSyncProvider.notifier).requestAutoSync();
        } catch (_) {
          // provider 已释放等情况忽略。
        }
      }
    } catch (e) {
      DeckLog.instance.warn('pomo', '记录写入失败：$e');
    }
  }

  void _bumpRevision() {
    try {
      _ref.read(pomodoroRevisionProvider.notifier).state++;
    } catch (_) {
      // provider 已释放（测试 / 退出）时忽略。
    }
  }

  Future<void> _persist() async {
    try {
      final json = {
        'phase': state.phase.index,
        'total': state.totalSeconds,
        'cycle': state.cycleCompleted,
        'index': state.focusIndex,
        'account': state.accountKey,
        'card': state.card?.toRuntimeJson(),
        'startedAt': state.periodStartedAt?.toUtc().millisecondsSinceEpoch,
        'running': state.running,
        'endsAt': state.endsAt?.toUtc().millisecondsSinceEpoch,
        'remainingMs': state.remainingMs,
      };
      await _store.writeMeta(_runtimeKey, jsonEncode(json));
    } catch (e) {
      DeckLog.instance.warn('pomo', 'runtime 落盘失败：$e');
    }
  }

  Future<void> _scheduleEndNotification(PomoPhase phase, DateTime at) async {
    if (!_settings.endNotification) return;
    final scheduler = _ref.read(reminderSchedulerProvider);
    if (scheduler == null) return;
    final strings = DeckStrings.current;
    final isFocus = phase == PomoPhase.focus;
    await scheduler.schedulePomodoroEnd(
      at: at,
      title: isFocus
          ? strings.pomoNotifyFocusDoneTitle
          : strings.pomoNotifyBreakDoneTitle,
      body: isFocus
          ? strings.pomoNotifyFocusDoneBody
          : strings.pomoNotifyBreakDoneBody,
    );
  }

  Future<void> _cancelNotification() async {
    try {
      await _ref.read(reminderSchedulerProvider)?.cancelPomodoroEnd();
    } catch (_) {
      // 平台不支持 / 测试环境：忽略。
    }
  }
}
