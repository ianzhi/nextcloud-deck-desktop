// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

/// 从「沙盒版」搬到「非沙盒版」的一次性数据搬迁。
///
/// 0.1.0 之前的构建开了 App Sandbox，数据落在
/// `~/Library/Containers/<bundle>/Data/...`；自动更新要写自己所在的 .app，
/// 沙盒下做不到，所以之后的版本去掉了沙盒，路径变成普通的
/// `~/Library/Application Support/...`。不搬的话老用户会看到「全部账号消失」。
///
/// 这个函数必须在任何 SharedPreferences / path_provider 调用**之前**跑：
/// NSUserDefaults 会缓存，文件搬晚了就不生效了。
class LegacyDataMigration {
  LegacyDataMigration({
    this.bundleId = 'com.ianzhi.flutterNcDeck',
    String? home,
  }) : home = home ?? Platform.environment['HOME'] ?? '';

  final String bundleId;
  final String home;

  String get _containerRoot =>
      '$home/Library/Containers/$bundleId/Data/Library';

  /// 返回做了什么（空列表表示没什么可搬的），方便启动时打一行日志。
  Future<List<String>> run() async {
    final done = <String>[];
    if (home.isEmpty) return done;

    final oldPrefs = File('$_containerRoot/Preferences/$bundleId.plist');
    final newPrefs = File('$home/Library/Preferences/$bundleId.plist');
    if (oldPrefs.existsSync() && !newPrefs.existsSync()) {
      try {
        newPrefs.parent.createSync(recursive: true);
        oldPrefs.copySync(newPrefs.path);
        done.add('偏好设置');
      } catch (_) {
        // 搬不动就算了，用户重新登录一次也能用
      }
    }

    // 看板缓存：整目录搬，断网时还能直接打开上次的看板
    final oldCache = Directory(
        '$_containerRoot/Application Support/$bundleId/deck-cache');
    final newCache = Directory(
        '$home/Library/Application Support/$bundleId/deck-cache');
    if (oldCache.existsSync() && !newCache.existsSync()) {
      try {
        newCache.parent.createSync(recursive: true);
        final copy = await Process.run('ditto', [oldCache.path, newCache.path]);
        if (copy.exitCode == 0) done.add('看板缓存');
      } catch (_) {
        // 同上
      }
    }

    return done;
  }
}
