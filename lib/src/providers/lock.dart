// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/biometric.dart';
import 'package:flutter_nc_deck/src/state/lock_controller.dart';

/// 生物认证 + 原生锁定状态的桥。整个应用一个实例。
final biometricProvider = Provider<BiometricService>((ref) => BiometricService());

/// 锁屏状态：锁没锁、为什么锁、错了几次、冷却到几点。
///
/// 界面只读它、调方法；不缓存「解锁过」的结论——那个状态在控制器里，
/// 免得界面上开两个入口就各记一份。
final lockControllerProvider =
    StateNotifierProvider<LockController, LockStatus>((ref) {
  // 不用再 ref.onDispose(dispose)：StateNotifierProvider 自己会在销毁时
  // 调 notifier.dispose，再挂一次就是「dispose 两次」。
  return LockController(ref);
});

/// 只要「锁没锁」这一位的地方（外壳、托盘、通知抑制）用它，
/// 避免因为「错了几次」这类细节把自己重建一遍。
final lockedProvider = Provider<bool>(
    (ref) => ref.watch(lockControllerProvider.select((s) => s.locked)));
