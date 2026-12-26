// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 应用目录的**单飞**取法。
///
/// `path_provider` 每次调用都是一次平台通道往返，启动时平台线程正忙着建窗口，
/// 实测首次要 ~190ms、紧接着第二次也要 ~18ms。启动链路上有好几处都要这个
/// 目录（日志、缓存库、迁移、更新检查），各自去问一遍等于反复排队。
///
/// 这里做两件事：
/// 1. 同一个目录只问一次，后来者等同一个 Future；
/// 2. 允许在启动最早处 `warmUp()` 先把请求发出去，不等结果——真正需要它的
///    地方再 `await`，那时通常已经回来了。
class AppPaths {
  AppPaths._();

  static Future<Directory>? _support;
  static Future<Directory>? _documents;

  static Future<Directory> support() => _support ??= getApplicationSupportDirectory();

  static Future<Directory> documents() =>
      _documents ??= getApplicationDocumentsDirectory();

  /// 尽早把请求发出去，不阻塞调用方。重复调用无副作用。
  static void warmUp() {
    unawaited(support());
  }
}
