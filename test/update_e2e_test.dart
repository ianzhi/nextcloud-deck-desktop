// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_nc_deck/src/core/updater.dart';
import 'package:flutter_test/flutter_test.dart';

/// 自动更新的端到端测试：真的下载 dmg、真的挂载、真的把磁盘上的 .app 换掉。
///
/// 因为要联网、要挂载磁盘映像、还会替换目录，默认跳过；由
/// `tools/test-update-e2e.sh` 准备好素材后用环境变量打开：
///
/// ```
/// DECK_E2E_FEED=http://127.0.0.1:8931/latest.json \
/// DECK_E2E_TARGET="/tmp/xxx/apps/Deck Desktop.app" \
/// DECK_E2E_CACHE=/tmp/xxx/cache \
/// flutter test test/update_e2e_test.dart
/// ```
void main() {
  final feed = Platform.environment['DECK_E2E_FEED'];
  final target = Platform.environment['DECK_E2E_TARGET'];
  final cache = Platform.environment['DECK_E2E_CACHE'];
  final from = Platform.environment['DECK_E2E_FROM'] ?? '0.1.0';
  final to = Platform.environment['DECK_E2E_TO'] ?? '0.1.1';

  test(
    '从 $from 自动更新到 $to：下载 → 校验 → 解包 → 换包',
    () async {
      final app = target!;
      expect(File('$app/Contents/Info.plist').existsSync(), isTrue,
          reason: '目标应用不存在：$app');

      final service = UpdateService(
        feedUrl: feed,
        runningAppPath: app,
        cacheDir: Directory(cache!),
      );
      expect(service.canSelfUpdate, isTrue, reason: '目标目录应可写');

      final release = await service.check(currentVersion: from);
      expect(release, isNotNull, reason: '本地发布源里应该有更新');
      expect(release!.version, to);

      final dmg = await service.download(release);
      expect(dmg.existsSync(), isTrue);
      expect(dmg.lengthSync(), greaterThan(1024 * 1024));

      final newApp = await service.extractApp(dmg);
      expect(Directory(newApp).existsSync(), isTrue);
      expect(_plistVersion(newApp), to, reason: '解出来的应用版本应该是新版本');

      // relaunch=false：测试里不真的开窗口；pidOverride 用一个不存在的 pid，
      // 否则换包脚本会一直等「当前进程」退出，而当前进程就是测试自己。
      await service.installAndRestart(newApp,
          relaunch: false, pidOverride: 999999);

      // 换包脚本是异步跑起来的，给它几秒钟
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (DateTime.now().isBefore(deadline)) {
        if (_plistVersion(app) == to) break;
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }

      expect(_plistVersion(app), to, reason: '磁盘上的应用应该已经换成新版本');

      // 清理同样在脚本里，跟换包不是同一步，得再等一会儿
      final cleanupDeadline = DateTime.now().add(const Duration(seconds: 20));
      while (DateTime.now().isBefore(cleanupDeadline)) {
        if (!Directory(newApp).existsSync()) break;
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
      expect(Directory(newApp).existsSync(), isFalse,
          reason: '拷完之后中间产物要清掉');
    },
    skip: (feed == null || target == null || cache == null)
        ? '需要 DECK_E2E_FEED / DECK_E2E_TARGET / DECK_E2E_CACHE'
        : null,
    timeout: const Timeout(Duration(minutes: 4)),
  );
}

String _plistVersion(String appPath) {
  final r = Process.runSync('/usr/libexec/PlistBuddy', [
    '-c',
    'Print :CFBundleShortVersionString',
    '$appPath/Contents/Info.plist',
  ]);
  return (r.stdout as String).trim();
}
