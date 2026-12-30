// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/pomodoro_store.dart';
import 'package:flutter_nc_deck/src/providers/core.dart';
import 'package:flutter_nc_deck/src/providers/pomodoro.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_controller.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_settings.dart';

/// 一次同步的结果状态，设置页据此显示转圈 / 上次时间 / 错误。
class PomoSyncState {
  const PomoSyncState({
    this.running = false,
    this.lastAt,
    this.uploaded = 0,
    this.downloaded = 0,
    this.error,
    this.booted = false,
  });

  final bool running;
  final DateTime? lastAt;
  final int uploaded;
  final int downloaded;
  final String? error;
  final bool booted;

  PomoSyncState copyWith({
    bool? running,
    DateTime? lastAt,
    int? uploaded,
    int? downloaded,
    String? error,
    bool clearError = false,
    bool? booted,
  }) =>
      PomoSyncState(
        running: running ?? this.running,
        lastAt: lastAt ?? this.lastAt,
        uploaded: uploaded ?? this.uploaded,
        downloaded: downloaded ?? this.downloaded,
        error: clearError ? null : (error ?? this.error),
        booted: booted ?? this.booted,
      );
}

/// 番茄钟记录与用户自己的 Nextcloud 网盘之间的同步。
///
/// 远端布局：
/// `<同步根>/records/<账号哈希>/<设备ID>/<yyyy-MM-dd>.jsonl`
///
/// 每台设备只覆盖自己的日期分片（单写者，PUT 整文件安全）；拉取时遍历所有
/// 设备分片，按记录 UUID 做「updated_at 新者胜」的合并，删除通过 `deleted`
/// 墓碑传播。不做实时双向，只在用户点「立即同步」（以及后续完成番茄后）跑。
class PomodoroSyncController extends StateNotifier<PomoSyncState> {
  PomodoroSyncController(this._ref) : super(const PomoSyncState()) {
    _restoreLast();
  }

  final Ref _ref;
  static const _lastKey = 'pomodoro.sync.last.v1';

  PomodoroStore get _store => _ref.read(pomodoroStoreProvider);
  PomodoroSettings get _settings => _ref.read(pomodoroSettingsProvider);

  /// 自动同步串行链：番茄可能在自动连跑（专注→休息）时连续落库，
  /// 后一次排队等前一次传完，避免并发覆盖同一天的分片。
  Future<void>? _chain;

  /// 不依赖 BuildContext 判断默认目录语言：优先应用内语言设置，
  /// 选「跟随系统」时退回操作系统语言。
  bool resolveChinese() {
    final language =
        _ref.read(settingsProvider).valueOrNull?.language ?? DeckLanguage.system;
    if (language == DeckLanguage.zh) return true;
    if (language == DeckLanguage.en) return false;
    return Platform.localeName.toLowerCase().startsWith('zh');
  }

  /// 完成 / 中断写库后静默调用：没开同步就直接忽略，失败只记日志，
  /// 不弹提示、不打断计时。
  void requestAutoSync() {
    if (!_settings.syncEnabled) return;
    _chain = (_chain ?? Future<void>.value()).then((_) async {
      try {
        await syncNow();
      } catch (e) {
        DeckLog.instance.warn('pomo-sync', '自动同步失败：$e');
      }
    });
  }

  Future<void> _restoreLast() async {
    try {
      final raw = await _store.readMeta(_lastKey);
      if (raw == null || raw.isEmpty) {
        state = state.copyWith(booted: true);
        return;
      }
      final json = jsonDecode(raw) as Map<String, dynamic>;
      state = PomoSyncState(
        booted: true,
        lastAt: DateTime.fromMillisecondsSinceEpoch(
            (json['at'] as num?)?.toInt() ?? 0),
        uploaded: (json['up'] as num?)?.toInt() ?? 0,
        downloaded: (json['down'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      state = state.copyWith(booted: true);
    }
  }

  /// FNV-1a 32 位短哈希，只用于把账号 id 变成安全的单层目录名。
  static String accountHash(String accountId) {
    var hash = 0x811c9dc5;
    for (final code in accountId.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return 'acc_${hash.toRadixString(16).padLeft(8, '0')}';
  }

  String _dateKey(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  Future<void> syncNow({bool? chinese}) async {
    if (state.running) return;
    final account = _ref.read(activeAccountProvider);
    final files = _ref.read(filesBrowserProvider);
    final settings = _settings;
    if (account == null || files == null) {
      state = state.copyWith(error: 'no-account');
      return;
    }
    final useChinese = chinese ?? resolveChinese();

    state = state.copyWith(running: true, clearError: true);
    var uploaded = 0;
    var downloaded = 0;
    try {
      final root = settings.effectiveSyncDir(chinese: useChinese);
      final accountDir = '$root/records/${accountHash(account.id)}';
      await files.ensurePath(accountDir);

      uploaded = await _uploadOwnShards(
        accountId: account.id,
        accountDir: accountDir,
        deviceId: settings.deviceId,
      );
      downloaded = await _downloadAndMerge(accountDir);

      final now = DateTime.now();
      await _store.writeMeta(
        _lastKey,
        jsonEncode({
          'at': now.millisecondsSinceEpoch,
          'up': uploaded,
          'down': downloaded,
        }),
      );
      // 合并可能写入了新记录，通知统计重查。
      _ref.read(pomodoroRevisionProvider.notifier).state++;
      state = PomoSyncState(
        running: false,
        lastAt: now,
        uploaded: uploaded,
        downloaded: downloaded,
        booted: true,
      );
    } catch (e) {
      DeckLog.instance.warn('pomo-sync', '同步失败：$e');
      state = state.copyWith(running: false, error: '$e');
    }
  }

  /// 把本设备按日期分片全量覆盖上传；返回上传的记录条数。
  Future<int> _uploadOwnShards({
    required String accountId,
    required String accountDir,
    required String deviceId,
  }) async {
    final files = _ref.read(filesBrowserProvider)!;
    final device = deviceId.isEmpty ? 'unknown' : deviceId;
    final all = await _store.allSessions(accountId, includeDeleted: true);
    final mine = all.where((s) => s.deviceId == device).toList();
    if (mine.isEmpty) return 0;

    final byDate = <String, List<PomodoroSession>>{};
    for (final s in mine) {
      byDate.putIfAbsent(_dateKey(s.startedAt), () => []).add(s);
    }

    final deviceDir = '$accountDir/$device';
    await files.ensurePath(deviceDir);
    final syncedIds = <String>[];
    for (final entry in byDate.entries) {
      final lines = entry.value.map((s) => jsonEncode(s.toJsonl())).join('\n');
      await files.putText('$deviceDir/${entry.key}.jsonl', '$lines\n');
      syncedIds.addAll(entry.value.map((s) => s.id));
    }
    // 墓碑行也保持 dirty 直到上传成功；markSynced 只清 dirty，不删墓碑。
    await _store.markSynced(syncedIds);
    return mine.length;
  }

  /// 列出所有设备分片并按 UUID + updatedAt 合并；返回写入/更新条数。
  Future<int> _downloadAndMerge(String accountDir) async {
    final files = _ref.read(filesBrowserProvider)!;
    final localUpdated =
        await _store.updatedAtMap(_ref.read(activeAccountProvider)!.id);
    var written = 0;

    final devices = await files.list(accountDir);
    for (final deviceFolder in devices) {
      if (!deviceFolder.isFolder) continue;
      final shards = await files.list(deviceFolder.path);
      for (final file in shards) {
        if (file.isFolder || !file.name.endsWith('.jsonl')) continue;
        final text = await files.getText(file.path);
        if (text == null || text.trim().isEmpty) continue;
        for (final line in const LineSplitter().convert(text)) {
          final trimmed = line.trim();
          if (trimmed.isEmpty) continue;
          try {
            final remote = PomodoroSession.fromJsonl(
              jsonDecode(trimmed) as Map<String, dynamic>,
            );
            final localAt = localUpdated[remote.id];
            // 本机已有更新的版本（含本机刚产生、还没上传的修改）时不覆盖。
            if (localAt != null && localAt > remote.updatedAt) continue;
            await _store.upsertSession(remote);
            written++;
          } catch (e) {
            DeckLog.instance.warn('pomo-sync', '跳过无法解析的行：$e');
          }
        }
      }
    }
    return written;
  }
}

final pomodoroSyncProvider =
    StateNotifierProvider<PomodoroSyncController, PomoSyncState>(
  (ref) => PomodoroSyncController(ref),
);
