// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import '../i18n/deck_strings.dart';

/// 从「沙盒版」搬到「非沙盒版」的一次性数据搬迁。
///
/// 0.1.0 之前的构建开了 App Sandbox，数据落在
/// `~/Library/Containers/<bundle>/Data/...`；自动更新要写自己所在的 .app，
/// 沙盒下做不到，所以之后的版本去掉了沙盒，路径变成普通的
/// `~/Library/Application Support/...`。不搬的话老用户会看到「全部账号消失」。
///
/// 这个函数必须在任何 SharedPreferences / path_provider 调用**之前**跑：
/// NSUserDefaults 会缓存，文件搬晚了就不生效了。
///
/// 注意：判断「新位置有没有数据」不能只看 plist 存不存在——非沙盒版本一启动就会
/// 写窗口尺寸，plist 立刻就有了，于是早期版本会以为已经迁过，账号还是丢了。
/// 这里改成按「有没有账号配置」判断，并且**合并**而不是整份覆盖，
/// 保留新版本已经写下的窗口尺寸。
class LegacyDataMigration {
  LegacyDataMigration({
    this.bundleId = 'com.ianzhi.flutterNcDeck',
    String? home,
  }) : home = home ?? Platform.environment['HOME'] ?? '';

  final String bundleId;
  final String home;

  /// 判断「新位置是否已经有账号」用的键，写在这里避免和配置层各写一份。
  static const accountKey = 'flutter.nc_deck_settings_v3';

  String get _containerRoot =>
      '$home/Library/Containers/$bundleId/Data/Library';

  /// 返回做了什么（空列表表示没什么可搬的），方便启动时打一行日志。
  Future<List<String>> run() async {
    final done = <String>[];
    if (home.isEmpty) return done;

    final oldPrefs = File('$_containerRoot/Preferences/$bundleId.plist');
    if (oldPrefs.existsSync() && !await _hasAccounts()) {
      final moved = await _migratePrefs(oldPrefs);
      if (moved > 0) done.add(DeckStrings.current.migratedPrefs(moved));
    }

    // 看板缓存：整目录搬，断网时还能直接打开上次的看板
    final oldCache =
        Directory('$_containerRoot/Application Support/$bundleId/deck-cache');
    final newCache =
        Directory('$home/Library/Application Support/$bundleId/deck-cache');
    if (oldCache.existsSync() && !newCache.existsSync()) {
      try {
        newCache.parent.createSync(recursive: true);
        final copy = await Process.run('ditto', [oldCache.path, newCache.path]);
        if (copy.exitCode == 0) {
          done.add(DeckStrings.current.migratedBoardCache);
        }
      } catch (_) {
        // 同上
      }
    }

    return done;
  }

  /// 新位置是否已经有账号。查 cfprefsd 而不是查文件，避免读到 shell 层的旧值。
  Future<bool> _hasAccounts() async {
    try {
      final result =
          await Process.run('defaults', ['read', bundleId, accountKey]);
      if (result.exitCode != 0) return false;
      final raw = (result.stdout as String).trim();
      if (raw.isEmpty) return false;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return false;
      final accounts = decoded['accounts'];
      return accounts is List && accounts.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// 把老 plist 里的字符串项逐条写进当前的偏好设置域。
  ///
  /// 用 `defaults write` 而不是直接拷文件：cfprefsd 已经在跑并且缓存着这个域，
  /// 拷文件它看不见，只有走 defaults 才会同步到进程里。
  Future<int> _migratePrefs(File oldPrefs) async {
    var count = 0;
    try {
      final converted = await Process.run(
        'plutil',
        ['-convert', 'json', '-o', '-', oldPrefs.path],
      );
      if (converted.exitCode != 0) return count;
      final decoded = jsonDecode(converted.stdout as String);
      if (decoded is! Map) return count;
      for (final entry in decoded.entries) {
        final key = entry.key as String;
        final value = entry.value;
        // SharedPreferences 在 macOS 上只存字符串，其它类型不归它管
        if (value is! String) continue;
        final write = await Process.run(
          'defaults',
          ['write', bundleId, key, '-string', value],
        );
        if (write.exitCode == 0) count++;
      }
    } catch (_) {
      // 搬不动就算了，用户重新登录一次也能用
    }
    return count;
  }
}
