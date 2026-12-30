// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 番茄钟的设备级设置（不随账号变化）。
///
/// 时长单位都是分钟；同步目录只存「用户显式选过」的路径，没选过时由界面
/// 按当前语言给默认值，避免把某一种语言的默认目录永久写死在配置里。
class PomodoroSettings {
  const PomodoroSettings({
    this.enabled = true,
    this.focusMinutes = 25,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.longEvery = 4,
    this.autoStartBreak = true,
    this.autoStartFocus = false,
    this.endNotification = true,
    this.endSound = true,
    this.syncEnabled = false,
    this.syncDir,
    this.deviceId = '',
  });

  /// 番茄钟总开关，默认启用。关闭后隐藏除设置外的全部入口并停止计时/通知。
  final bool enabled;

  final int focusMinutes;
  final int shortBreakMinutes;
  final int longBreakMinutes;

  /// 每完成 N 个专注番茄进入一次长休息。
  final int longEvery;

  /// 专注结束后自动开始休息。
  final bool autoStartBreak;

  /// 休息结束后自动开始下一个专注。
  final bool autoStartFocus;

  /// 阶段结束发系统通知。
  final bool endNotification;

  /// 结束提示音（通知渠道声音；应用在前台时的轻提示后续可再接）。
  final bool endSound;

  /// 是否把记录同步到当前账号的 WebDAV 网盘。默认关闭。
  final bool syncEnabled;

  /// 用户自选的同步根目录；null 表示用按语言的默认目录。
  final String? syncDir;

  /// 本设备在同步分片路径里的标识，首次生成后不变。
  final String deviceId;

  PomodoroSettings copyWith({
    bool? enabled,
    int? focusMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? longEvery,
    bool? autoStartBreak,
    bool? autoStartFocus,
    bool? endNotification,
    bool? endSound,
    bool? syncEnabled,
    String? syncDir,
    bool clearSyncDir = false,
    String? deviceId,
  }) =>
      PomodoroSettings(
        enabled: enabled ?? this.enabled,
        focusMinutes: focusMinutes ?? this.focusMinutes,
        shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
        longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
        longEvery: longEvery ?? this.longEvery,
        autoStartBreak: autoStartBreak ?? this.autoStartBreak,
        autoStartFocus: autoStartFocus ?? this.autoStartFocus,
        endNotification: endNotification ?? this.endNotification,
        endSound: endSound ?? this.endSound,
        syncEnabled: syncEnabled ?? this.syncEnabled,
        syncDir: clearSyncDir ? null : (syncDir ?? this.syncDir),
        deviceId: deviceId ?? this.deviceId,
      );

  Map<String, Object?> toJson() => {
        'enabled': enabled,
        'focusMinutes': focusMinutes,
        'shortBreakMinutes': shortBreakMinutes,
        'longBreakMinutes': longBreakMinutes,
        'longEvery': longEvery,
        'autoStartBreak': autoStartBreak,
        'autoStartFocus': autoStartFocus,
        'endNotification': endNotification,
        'endSound': endSound,
        'syncEnabled': syncEnabled,
        'syncDir': syncDir,
        'deviceId': deviceId,
      };

  factory PomodoroSettings.fromJson(Map<String, dynamic> json) {
    int intOr(String key, int fallback) {
      final v = json[key];
      return v is num ? v.toInt() : fallback;
    }

    bool boolOr(String key, bool fallback) {
      final v = json[key];
      return v is bool ? v : fallback;
    }

    return PomodoroSettings(
      enabled: boolOr('enabled', true),
      focusMinutes: intOr('focusMinutes', 25).clamp(1, 180),
      shortBreakMinutes: intOr('shortBreakMinutes', 5).clamp(1, 60),
      longBreakMinutes: intOr('longBreakMinutes', 15).clamp(1, 60),
      longEvery: intOr('longEvery', 4).clamp(2, 12),
      autoStartBreak: boolOr('autoStartBreak', true),
      autoStartFocus: boolOr('autoStartFocus', false),
      endNotification: boolOr('endNotification', true),
      endSound: boolOr('endSound', true),
      syncEnabled: boolOr('syncEnabled', false),
      syncDir: json['syncDir'] as String?,
      deviceId: (json['deviceId'] as String?) ?? '',
    );
  }

  /// 中文环境的默认同步目录。
  static const defaultDirZh = '/软件/DeckDesktop/番茄钟';

  /// 英文及其它语言的默认同步目录（ASCII 路径，规避个别 WebDAV 编码问题）。
  static const defaultDirEn = '/Software/DeckDesktop/Pomodoro';

  /// 没显式选过目录时，按是否中文取默认值。
  String effectiveSyncDir({required bool chinese}) {
    final custom = syncDir;
    if (custom != null && custom.trim().isNotEmpty) return custom.trim();
    return chinese ? defaultDirZh : defaultDirEn;
  }
}

/// 设置的读写与变更通知。
class PomodoroSettingsController extends StateNotifier<PomodoroSettings> {
  PomodoroSettingsController() : super(const PomodoroSettings()) {
    // 任何界面（侧栏/托盘/设置页）第一次 watch 时就开始读盘，避免开关类
    // 状态在持久值返回前闪一下默认值。load() 自身幂等。
    unawaited(load());
  }

  static const _key = 'nc_deck_pomodoro_settings_v1';

  Future<void>? _loading;

  /// 启动后读一次；重复调用复用同一个 Future。
  Future<void> load() => _loading ??= _doLoad();

  Future<void> _doLoad() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      var settings = const PomodoroSettings();
      if (raw != null && raw.isNotEmpty) {
        settings = PomodoroSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }
      if (settings.deviceId.isEmpty) {
        settings = settings.copyWith(deviceId: _generateDeviceId());
        await _persist(settings);
      }
      if (mounted) state = settings;
    } catch (_) {
      // 配置坏了不影响计时：用默认值，下次修改时覆盖写回。
    }
  }

  Future<void> update(PomodoroSettings next) async {
    state = next;
    await _persist(next);
  }

  Future<void> _persist(PomodoroSettings settings) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(settings.toJson()));
    } catch (_) {
      // 落盘失败不挡当前计时；内存态仍然有效。
    }
  }

  static String _generateDeviceId() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(6, (_) => rnd.nextInt(256));
    return 'dev-${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
  }
}

/// 番茄钟设置 provider。界面和计时控制器都 watch 它。
final pomodoroSettingsProvider =
    StateNotifierProvider<PomodoroSettingsController, PomodoroSettings>(
  (ref) => PomodoroSettingsController(),
);
