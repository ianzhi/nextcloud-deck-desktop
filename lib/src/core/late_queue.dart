// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_nc_deck/src/core/deck_log.dart';

/// 首帧后任务的错峰队列：一次只跑一件，跑完再等 [gap] 才发下一件。
///
/// 为什么需要它：这些活本身都是毫秒级系统调用（建目录 1ms、开库几十毫秒），
/// 但如果在同一瞬间全部发起，完成回调会一起堆在主 isolate 上等，
/// 实测同一句 `Directory.create` 在启动瞬间要 74~559ms、在安静时刻只要 1ms。
/// 排成队列后每一件都能拿到「没人和我抢」的主线程。
///
/// 队列是「跑完再等间隔」而不是「按固定时间点发」：前一件慢（比如联网）
/// 后一件自然顺延，不会两件叠在一起。
class LateQueue {
  LateQueue({
    required this.name,
    this.gap = const Duration(milliseconds: 200),
    Duration startAfter = Duration.zero,
  }) : _tail = startAfter > Duration.zero
            ? Future<void>.delayed(startAfter)
            : null;

  /// 日志里用的队列名，方便看出是哪个车道上的任务。
  final String name;

  /// 前一件结束后到下一件发起之间的间隔。
  final Duration gap;

  Future<void>? _tail;
  int _queued = 0;
  bool _disposed = false;

  /// 还有多少件没跑（含正在跑的）。
  int get pending => _queued;

  /// 入队。任务抛出的异常会被吞掉并记进日志 —— 后台活失败不该弄死应用。
  void add(String label, Future<void> Function() task) {
    if (_disposed) return;
    _queued++;
    // 车道里的第一件不用等间隔：startAfter 已经负责了「起步延时」，
    // 再叠一个 gap 只会让第一位任务（通常是 cache.open）白等。
    final first = _tail == null;
    _tail = (_tail ?? Future<void>.value()).then((_) async {
      if (_disposed) return;
      if (!first && gap > Duration.zero) await Future<void>.delayed(gap);
      if (_disposed) return;
      try {
        await task();
      } catch (e, s) {
        DeckLog.instance.warn('perf', 'late[$name/$label] 失败：$e\n$s');
      }
    }).whenComplete(() => _queued--);
  }

  /// 不再接受新任务（已入队的照常跑完）。
  void dispose() => _disposed = true;
}
