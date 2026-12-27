// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 启动与渲染计时：应用里所有「这一次到底花了多久」都从这个口子出去。
///
/// 约定（改之前先读一遍）：
/// - 日志 tag 固定 `perf`，一行一条，形态 `名字 123ms（启动 456ms）`。
///   日志查看器里搜 `perf`，就能按时间顺序把一次启动 / 一次切页读成一条链路。
/// - 进程刚起来时日志还没绑目录（[DeckLog.add] 没有目录就直接丢），所以早于
///   attach 的刻度先落在内存里，[Perf.flushBuffer] 在 attach 之后补写回去。
/// - 计时本身不许拖慢被测对象：只读 Stopwatch、不 await、不做 I/O。
/// - 关掉时只留一个 bool 判断，调用方不用写 `if`。
library;

import 'dart:ui' show FramePhase;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'package:flutter_nc_deck/src/core/deck_log.dart';

/// 日志里的模块名。跟 http / sync / calendar 这些并列，一眼能筛出来。
const String perfTag = 'perf';

/// 启动计时 + 触发点（点击/切页）对齐 + 刻度缓冲。
class Perf {
  Perf._();

  /// 全局开关：**只在非 release 构建里默认打开**。production 包不带计时，
  /// 既省掉每秒的帧回调与日志，也不让用户日志里出现一堆开发期刻度。
  static bool enabled = !kReleaseMode;

  /// 进程内单调时钟：所有相对时刻都以它为准，不受系统改时间影响。
  static final Stopwatch _clock = Stopwatch();
  static final Stopwatch _boot = Stopwatch();

  /// attach 之前攒下的刻度，等日志能落盘了再补写。
  ///
  /// 带上打点那一刻的时间：补写时不能拿「现在」当时间戳，否则启动早期的
  /// 几条会全挤在同一毫秒上，看日志时对不上先后。
  static final List<(DateTime, String)> _buffer = [];

  static int _lastInputMs = 0;
  static int _lastNavMs = 0;

  /// 本次运行里各刻度的耗时 / 时刻，只给 [summary] 拼一行汇总用。
  static final Map<String, int> _costs = {};
  static final Map<String, int> _marks = {};

  /// 程序第一行调用。重复调用无副作用。
  static void start() {
    if (_clock.isRunning) return;
    _clock.start();
    _boot.start();
  }

  /// 从进程启动到现在（ms）。
  static int get sinceBootMs => _boot.elapsedMilliseconds;

  static int get _nowMs => _clock.elapsedMilliseconds;

  /// 记一个「此刻」刻度。用于那些只需要时间点、不需要时长的步骤。
  static void mark(String name) {
    if (!enabled) return;
    _marks[name] = sinceBootMs;
    write('$name（启动 ${sinceBootMs}ms）');
  }

  /// 开一段可计时的区间。用 `span.end()` 收尾，中途可以 `lap`。
  static PerfSpan span(String name) => PerfSpan._(name);

  /// 只在第一次调用时返回 span，后续返回 null。
  ///
  /// 给「首帧构建」这类只关心第一次的埋点用：`build` 每帧都会跑，
  /// 每次都计时会变成噪音（而且本身也要花时间）。
  static PerfSpan? spanOnce(String name) {
    if (!enabled) return null;
    if (!_onceUsed.add(name)) return null;
    return PerfSpan._(name);
  }

  static final Set<String> _onceUsed = {};

  /// 指针按下：页面首帧日志会带上「点击后 Xms」，也就是用户真正感到的延迟。
  static void noteInput() {
    if (!enabled) return;
    _lastInputMs = _nowMs;
  }

  /// 切换页面 / 切看板这类由代码发起的跳转，同样算一个触发点。
  static void markNav() {
    if (!enabled) return;
    _lastNavMs = _nowMs;
  }

  /// 「点击后 Xms」尾巴：取指针与跳转里更近的那个触发点；都没有就空串。
  static String get triggerHint {
    int? best;
    for (final at in [_lastInputMs, _lastNavMs]) {
      if (at <= 0) continue;
      final ms = _nowMs - at;
      if (best == null || ms < best) best = ms;
    }
    return best == null ? '' : '（点击后 ${best}ms）';
  }

  /// 写一条 perf 日志。日志还没绑目录时先存内存。
  ///
  /// 判定条件是「缓冲空了」而不是「目录绑上了」：绑目录那一下到缓冲补写之间
  /// 还有几毫秒，这几毫秒里如果直写，就会插到更早的刻度前面去。
  static void write(String message) {
    if (!enabled) return;
    if (_buffer.isEmpty && DeckLog.instance.ready) {
      DeckLog.instance.info(perfTag, message);
      return;
    }
    if (_buffer.length >= 200) return;
    _buffer.add((DateTime.now(), message));
  }

  /// 日志 attach 之后把启动早期的刻度按原时间补写进去。可以重复调用。
  static void flushBuffer() {
    if (_buffer.isEmpty) return;
    final pending = List<(DateTime, String)>.of(_buffer);
    _buffer.clear();
    for (final (at, line) in pending) {
      DeckLog.instance.info(perfTag, line, at: at);
    }
  }

  /// 一行汇总：把本次启动的各段耗时压成一条日志。
  ///
  /// 单条刻度适合排查「哪一步慢」，而这条适合**对比两次改动**——粘两行
  /// 到聊天里就能看出整体是快了还是慢了，不用逐条对齐。
  static void summary() {
    if (!enabled) return;
    String label(String key) {
      final i = key.indexOf('.');
      return i < 0 ? key : key.substring(i + 1);
    }

    final boot = _costs.entries
        .where((e) => e.key.startsWith('boot.'))
        .map((e) => '${label(e.key)} ${e.value}ms')
        .toList();
    for (final name in ['boot.runApp', 'boot.first-frame']) {
      final at = _marks[name];
      if (at != null) boot.add('${label(name)} $at');
    }
    // 首帧后那几项是并发发起的，加起来没有意义，只报最慢的那一项。
    final late = _costs.entries.where((e) => e.key.startsWith('late.')).toList();
    final slowest = late.isEmpty
        ? null
        : late.reduce((a, b) => a.value >= b.value ? a : b);
    write('boot 汇总 · ${boot.join(' · ')} · '
        '${slowest == null ? 'late 未开始' : 'late 最慢 ${label(slowest.key)} ${slowest.value}ms（共 ${late.length} 项）'}');
  }

  /// 下一帧画完之后记一笔：`名字 累计 123ms（点击后 8ms）`。
  ///
  /// 用来量「点了之后到画面更新」这类只有一帧的间隔（切页、切视图、弹窗）。
  static void afterNextFrame(String name) {
    if (!enabled) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      write('$name（启动 ${sinceBootMs}ms）$triggerHint');
    });
  }
}

/// 一段可计时区间。`end` 只会生效一次，重复调用不会写两行日志。
class PerfSpan {
  PerfSpan._(this.name) : _sw = Stopwatch()..start();

  final String name;
  final Stopwatch _sw;
  bool _closed = false;

  /// 区间内部的分步刻度：`名字 · 分步 12ms`，用来定位慢在哪一段。
  void lap(String label) {
    if (!Perf.enabled || _closed) return;
    Perf.write('$name · $label ${_sw.elapsedMilliseconds}ms');
  }

  /// 收尾。`note` 里塞关键数量（几条、几字节），读日志时不用再翻代码。
  void end({String? note}) {
    if (_closed) return;
    _closed = true;
    if (!Perf.enabled) return;
    final ms = _sw.elapsedMilliseconds;
    Perf._costs[name] = ms;
    Perf.write('$name ${ms}ms（启动 ${Perf.sinceBootMs}ms）'
        '${note == null || note.isEmpty ? '' : ' · $note'}');
  }
}

/// 一帧里某些 widget 的 build 耗时累计。
///
/// [PerfFrames] 只能告诉你「这一帧 build 花了 134ms」，分不出是列壳、卡片、
/// 还是某个容器。这个探针按名字累加，帧后一行写清楚各层各占多少——只在
/// 非 release 构建开着，生产包连 Stopwatch 都不建。
class PerfBuild {
  PerfBuild._();

  static final Map<String, int> _us = {};
  static int _frames = 0;
  static bool _scheduled = false;

  /// 把一次 build 记进 [name] 名下；关掉时直接执行，不留开销。
  static T measure<T>(String name, T Function() body) {
    if (!Perf.enabled) return body();
    final sw = Stopwatch()..start();
    try {
      return body();
    } finally {
      sw.stop();
      add(name, sw.elapsedMicroseconds);
    }
  }

  static void add(String name, int micros) {
    if (!Perf.enabled) return;
    _us[name] = (_us[name] ?? 0) + micros;
    _frames++;
    if (_scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      final parts = _us.entries
          .map((e) => '${e.key} ${(e.value / 1000).round()}ms')
          .join(' · ');
      Perf.write('build 分项 $_frames 次 · $parts');
      _us.clear();
      _frames = 0;
      _scheduled = false;
    });
  }
}

/// 帧耗时统计：每秒汇总一次，只在「有超过 32ms 的帧」时才写一行。
///
/// build 慢是 Dart 侧的问题（重建太多、列表太大），raster 慢是 GPU 侧
/// （阴影、模糊、大图），两者分开记才知道该改哪边。
class PerfFrames {
  PerfFrames._();

  static bool enabled = !kReleaseMode;

  /// 超过这个就算抖动。16.7ms 是 60Hz 的一帧，留点余量免得日志全是噪音。
  static const int jankMs = 32;

  static bool _attached = false;
  static int _frames = 0;
  static int _frameSeq = 0;
  static int _lastVsyncUs = 0;
  static int _worstBuildUs = 0;
  static int _worstRasterUs = 0;
  static int _janky = 0;
  static int _windowStartMs = 0;

  /// 在 binding 初始化之后调用一次即可。重复调用无副作用。
  static void attach() {
    // release 包连回调都不挂：没有计时就不该有额外开销。
    if (_attached || !enabled) return;
    _attached = true;
    _windowStartMs = Perf.sinceBootMs;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  static void _onTimings(List<FrameTiming> timings) {
    if (!enabled) return;
    for (final t in timings) {
      final buildUs = t.buildDuration.inMicroseconds;
      final rasterUs = t.rasterDuration.inMicroseconds;
      // 启动头几帧单独记一条：首帧慢到底是 build 慢、raster 慢，还是
      // 「两帧之间空了 800ms」（等在平台线程 / 等资源），只能靠逐帧看。
      _frameSeq++;
      if (_frameSeq <= 5) {
        // vsync 时间戳是引擎的钟，和 Perf 的 Stopwatch 不是同一个起点，
        // 只做帧间相减，不跨钟比较。
        final vsync = t.timestampInMicroseconds(FramePhase.vsyncStart);
        final gap = _lastVsyncUs == 0 ? 0 : vsync - _lastVsyncUs;
        _lastVsyncUs = vsync;
        Perf.write('frame#$_frameSeq build ${(buildUs / 1000).round()}ms · '
            'raster ${(rasterUs / 1000).round()}ms'
            '${gap > 0 ? ' · 距上一帧 ${(gap / 1000).round()}ms' : ''}');
      }
      _frames++;
      if (buildUs > _worstBuildUs) _worstBuildUs = buildUs;
      if (rasterUs > _worstRasterUs) _worstRasterUs = rasterUs;
      if (buildUs > jankMs * 1000 || rasterUs > jankMs * 1000) _janky++;
    }
    // 按秒汇总；窗口没满就等下一批。
    final window = Perf.sinceBootMs - _windowStartMs;
    if (window < 1000) return;
    if (_worstBuildUs <= jankMs * 1000 && _worstRasterUs <= jankMs * 1000) {
      _reset();
      return;
    }
    Perf.write('frames $_frames 帧/${window}ms · '
        'build 最大 ${(_worstBuildUs / 1000).round()}ms · '
        'raster 最大 ${(_worstRasterUs / 1000).round()}ms · '
        '超 ${jankMs}ms 的 $_janky 帧');
    _reset();
  }

  static void _reset() {
    _frames = 0;
    _worstBuildUs = 0;
    _worstRasterUs = 0;
    _janky = 0;
    _windowStartMs = Perf.sinceBootMs;
  }
}

/// 只在 debug（`flutter run`）下打一行控制台，方便边跑边看，不落盘。
void perfDebug(String message) {
  if (!kReleaseMode) debugPrint('perf: $message');
}
