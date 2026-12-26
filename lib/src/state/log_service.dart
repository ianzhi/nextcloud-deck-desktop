// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/app_paths.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';

/// 日志的运行时装配：目录、设置跟随、读取/清理/导出。
///
/// [DeckLog] 自己只管写；这一层把「用户设置」和「磁盘位置」接上去，
/// 设置一改立刻生效（关掉就停写，改跨度下次落盘就按新跨度裁）。
class LogService {
  LogService(this._ref);

  final Ref _ref;

  DeckLog get log => DeckLog.instance;

  bool _attached = false;

  /// 绑目录 + 按当前设置生效。重复调用是安全的。
  Future<void> start() async {
    final settings = await _ref.read(settingsProvider.future);
    if (!_attached) {
      try {
        final base = await AppPaths.support();
        await log.attach(Directory('${base.path}/logs'), _configOf(settings));
        _attached = true;
      } catch (e) {
        // 拿不到应用目录（极少见）：日志退回「不落盘」，业务照跑。
        log.warn('app', '日志目录不可用：$e');
        return;
      }
      log.info(
          'app',
          'log started（retain ${settings.logRetentionDays}d / '
              'cap ${settings.logMaxMegabytes}MB / '
              '${settings.logEnabled ? 'on' : 'off'}）');
      return;
    }
    log.configure(_configOf(settings));
  }

  DeckLogConfig _configOf(DeckSettings settings) => DeckLogConfig(
        enabled: settings.logEnabled,
        retentionDays: settings.logRetentionDays,
        maxMegabytes: settings.logMaxMegabytes,
      );

  /// 磁盘占用统计。
  ///
  /// **不先 flush**：这一行只是给用户看个大概（「N 条 · X MB」），为了几十条
  /// 还没落盘的日志去触发一次写盘不值当——实测这一下能把那一帧的尾时间拖到
  /// 300ms 以上。要看刚落的那几条，翻日志查看器就行。
  Future<DeckLogStats> stats() => log.stats();

  Future<List<DeckLogLine>> read({
    int limit = 200,
    DeckLogLevel minLevel = DeckLogLevel.info,
    String query = '',
  }) =>
      log.read(limit: limit, minLevel: minLevel, query: query);

  Future<void> clear() => log.clear();

  /// 日志目录的指纹：查看器跟随刷新时先比它，没变就跳过重读。
  Future<String> signature() => log.signature();

  /// 导出一份纯文本到应用目录下的 `logs-export/`，返回文件路径。
  ///
  /// 不写到 `logs/` 里面：那份目录会按跨度和总量被裁掉，导出件不该跟着消失。
  Future<String?> export() async {
    final path = log.directoryPath;
    if (path == null) return null;
    // 导出的是「此刻为止」的全部日志，缓冲里那批必须先落盘再读。
    await log.flushNow();
    final text = await log.exportText();
    try {
      final dir = Directory('${Directory(path).parent.path}/logs-export');
      await dir.create(recursive: true);
      final now = DateTime.now();
      String two(int v) => v.toString().padLeft(2, '0');
      final name = 'deck-log-${now.year}${two(now.month)}${two(now.day)}'
          '-${two(now.hour)}${two(now.minute)}${two(now.second)}.log';
      final file = File('${dir.path}/$name');
      await file.writeAsString(text, flush: true);
      return file.path;
    } catch (e) {
      log.warn('app', '日志导出失败：$e');
      return null;
    }
  }
}
