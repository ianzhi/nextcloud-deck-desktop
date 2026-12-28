// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/platform.dart';

/// 生物认证（macOS / iOS 的 Touch ID、Android 的指纹、Windows Hello）与
/// 原生锁定状态的桥。
///
/// 两件事放一起，是因为它们都在「解锁这件事」的两端：认证是输入，锁定状态是
/// 输出——后者要告诉 macOS 那边「现在锁着」，否则菜单快捷键（⌘Q / ⌘W）照样
/// 能把窗口关掉。
class BiometricService {
  BiometricService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  static const MethodChannel _lockChannel = MethodChannel('deck/lock');

  final LocalAuthentication _auth;

  bool _available = false;
  bool _probed = false;
  String _reason = '';

  /// 这台机器能不能用生物认证解锁。probe 之前一律 false。
  bool get available => _available;

  bool get probed => _probed;

  /// 这个平台值不值得把「生物认证」这一项摆出来。
  ///
  /// Linux 没有实现（local_auth 在那儿是空的），摆一个永远点不开的开关比
  /// 不摆更糟，所以整行隐藏。
  static bool get platformSupports =>
      isMobilePlatform || (isDesktopPlatform && !Platform.isLinux);

  /// 探测能力。启动后调一次、打开设置页时再对一次：用户可能刚去系统里录了指纹。
  Future<void> probe({String? reason}) async {
    if (reason != null) _reason = reason;
    if (!platformSupports) {
      _available = false;
      _probed = true;
      return;
    }
    try {
      final supported = await _auth.isDeviceSupported();
      final canCheck = await _auth.canCheckBiometrics;
      final types = await _auth.getAvailableBiometrics();
      _available = supported && canCheck && types.isNotEmpty;
    } catch (e) {
      DeckLog.instance.warn('lock', '生物认证探测失败：$e');
      _available = false;
    }
    _probed = true;
  }

  /// 唤一次系统认证。
  ///
  /// 返回 false 的两种情况（用户取消、认证没过）对界面是一个意思：没解开，
  /// 别弹错。真正的异常（没录入、被系统禁用）也按 false 处理并记日志，
  /// 用户看到的就是「按了没解开」，再去输密码即可。
  Future<bool> authenticate({String? reason}) async {
    if (!platformSupports) return false;
    final message = reason ?? _reason;
    if (message.isEmpty) return false;
    try {
      return await _auth.authenticate(
        localizedReason: message,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      DeckLog.instance.warn('lock', '生物认证未通过：$e');
      return false;
    }
  }

  /// 把锁定状态告诉原生层。没有实现的平台（Linux / Android / Windows 目前的
  /// 桥只做 macOS）会返回 notImplemented，忽略即可。
  Future<void> setNativeLock(bool locked) async {
    if (!Platform.isMacOS) return;
    try {
      await _lockChannel.invokeMethod<void>('setLocked', {'locked': locked});
    } catch (e) {
      DeckLog.instance.warn('lock', '原生锁定状态同步失败：$e');
    }
  }
}
