// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'platform.dart';

/// 和「系统」打交道的那点事情：应用图标角标、跳到系统的通知设置。
///
/// 这些能力各平台差异很大，所以统一走一个通道，做不到就返回 false，
/// 界面上相应地把入口藏起来，而不是给个按了没反应的开关。
class SystemShell {
  SystemShell._();

  static final SystemShell instance = SystemShell._();

  static const _channel = MethodChannel('deck/system');

  /// 有没有「应用图标角标」这回事。Android 的角标由启动器自己决定，
  /// 我们拿不到可靠接口，所以那边就不显示这个开关。
  bool get supportsAppIconBadge => Platform.isMacOS || Platform.isIOS;

  /// 能不能一键跳到系统的通知设置页。
  bool get supportsNotificationSettings =>
      Platform.isMacOS || Platform.isAndroid || Platform.isIOS;

  /// 设置图标角标；0 表示清掉。返回 false 表示这平台做不到。
  Future<bool> setAppIconBadge(int count) async {
    if (!supportsAppIconBadge) return false;
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setBadge',
        <String, Object?>{'count': count < 0 ? 0 : count},
      );
      return ok ?? false;
    } on PlatformException catch (e) {
      debugPrint('设置图标角标失败：$e');
      return false;
    } on MissingPluginException {
      // 跑测试或还没接原生实现的时候走到这里，安静跳过。
      return false;
    }
  }

  /// 打开本应用在系统设置里的通知页。
  Future<bool> openNotificationSettings() async {
    if (!supportsNotificationSettings) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('openNotificationSettings');
      return ok ?? false;
    } on PlatformException catch (e) {
      debugPrint('打开通知设置失败：$e');
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 角标只在这类平台上谈得上，界面据此决定显不显示。
  bool get isDesktop => isDesktopPlatform;
}
