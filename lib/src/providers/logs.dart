// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/log_service.dart';

/// 日志服务：绑目录、跟随设置、读取/清理/导出。
///
/// 设置一变就立刻生效（关掉即停写），所以这里顺便挂一条 settings 监听；
/// 监听只在服务被真正创建后才存在，界面上没进过设置页就不会有额外开销。
final logServiceProvider = Provider<LogService>((ref) {
  final service = LogService(ref);
  ref.listen(settingsProvider, (previous, next) {
    next.whenData((_) => unawaited(service.start()));
  });
  return service;
});

/// 设置页「查看日志」那一行右侧的「N 条 · X MB」。
///
/// 依赖 [logRevisionProvider] 做手动刷新：清理、改跨度、导出之后叫一次就好，
/// 不用为它开定时器。
final logRevisionProvider = StateProvider<int>((ref) => 0);

final logStatsProvider = FutureProvider<DeckLogStats>((ref) async {
  ref.watch(logRevisionProvider);
  return ref.watch(logServiceProvider).stats();
});
