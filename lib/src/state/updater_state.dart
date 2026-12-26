// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/in_app_notice.dart';
import 'package:flutter_nc_deck/src/core/updater.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum UpdateStage {
  /// 还没查过，或查完没结果。
  idle,
  checking,
  upToDate,
  available,
  downloading,
  installing,

  /// 出错了，[UpdateState.error] 里有原因。
  failed,
}

class UpdateState {
  const UpdateState({
    this.stage = UpdateStage.idle,
    this.release,
    this.progress = 0,
    this.error,
    this.lastChecked,
    this.autoChecked = false,
  });

  final UpdateStage stage;
  final UpdateRelease? release;

  /// 0–1；[UpdateState.stage] 为 downloading 时有意义。
  final double progress;
  final String? error;
  final DateTime? lastChecked;

  /// 启动时那次静默检查是否已经做过（避免重建时重复打接口）。
  final bool autoChecked;

  bool get busy =>
      stage == UpdateStage.checking ||
      stage == UpdateStage.downloading ||
      stage == UpdateStage.installing;

  UpdateState copyWith({
    UpdateStage? stage,
    UpdateRelease? release,
    double? progress,
    String? error,
    DateTime? lastChecked,
    bool? autoChecked,
    bool clearError = false,
    bool clearRelease = false,
  }) =>
      UpdateState(
        stage: stage ?? this.stage,
        release: clearRelease ? null : (release ?? this.release),
        progress: progress ?? this.progress,
        error: clearError ? null : (error ?? this.error),
        lastChecked: lastChecked ?? this.lastChecked,
        autoChecked: autoChecked ?? this.autoChecked,
      );
}

/// 更新的全部状态流转都在这里。界面只管读，不自己发请求。
class UpdateController extends StateNotifier<UpdateState> {
  UpdateController(
    this._service, {
    this.currentVersion = appVersion,
    this.onAvailable,
  }) : super(const UpdateState());

  final UpdateService _service;
  final String currentVersion;

  /// 查到新版本时回调一次：由 provider 接成「应用内浮层提示」，控制器自己
  /// 不认识界面，也不该认识。
  final void Function(UpdateRelease release)? onAvailable;

  CancelToken? _cancelToken;

  /// 启动时静默查一次：有新版本就把状态置为 available，让设置页出现红点。
  ///
  /// 不弹窗、不下载 —— 换包要退出应用，必须用户自己点。
  Future<void> checkOnStart() async {
    if (state.autoChecked) return;
    state = state.copyWith(autoChecked: true, stage: UpdateStage.checking);
    try {
      final release = await _service.check(currentVersion: currentVersion);
      if (!mounted) return;
      state = release == null
          ? state.copyWith(
              stage: UpdateStage.upToDate, lastChecked: DateTime.now())
          : state.copyWith(
              stage: UpdateStage.available,
              release: release,
              lastChecked: DateTime.now(),
            );
      if (release != null) onAvailable?.call(release);

      // 端到端测试用：查到就装，不等用户点。
      if (release != null &&
          Platform.environment['DECK_UPDATE_AUTO_INSTALL'] == '1') {
        await install();
      }
    } catch (e) {
      _service.log('启动检查失败：$e');
      if (!mounted) return;
      state = state.copyWith(
        stage: UpdateStage.idle,
        lastChecked: DateTime.now(),
      );
      // 启动时查失败不打扰用户：离线、限流都算正常情况
    }
  }

  Future<void> checkManually() async {
    state = state.copyWith(stage: UpdateStage.checking, clearError: true);
    try {
      final release = await _service.check(currentVersion: currentVersion);
      if (!mounted) return;
      state = release == null
          ? state.copyWith(
              stage: UpdateStage.upToDate,
              lastChecked: DateTime.now(),
              clearRelease: true,
            )
          : state.copyWith(
              stage: UpdateStage.available,
              release: release,
              lastChecked: DateTime.now(),
            );
      if (release != null) onAvailable?.call(release);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(
        stage: UpdateStage.failed,
        error: e is UpdateException
            ? e.message
            : DeckStrings.current.updateCheckFailed(e),
      );
    }
  }

  /// 下载 → 校验 → 解包 → 换包重启。成功的话这个进程会直接退出，不会返回。
  Future<void> install() async {
    final release = state.release;
    if (release == null) return;

    if (!_service.canSelfUpdate) {
      state = state.copyWith(
        stage: UpdateStage.failed,
        error: '${DeckStrings.current.updateParentNotWritable} '
            '${DeckStrings.current.updateDragToApplications}',
      );
      return;
    }

    state = state.copyWith(
        stage: UpdateStage.downloading, progress: 0, clearError: true);
    _cancelToken = CancelToken();
    try {
      final dmg = await _service.download(
        release,
        cancelToken: _cancelToken,
        onProgress: (received, total) {
          if (!mounted) return;
          final p = total > 0 ? received / total : 0.0;
          state = state.copyWith(progress: p.clamp(0, 1).toDouble());
        },
      );
      if (!mounted) return;

      state = state.copyWith(stage: UpdateStage.installing);
      final newApp = await _service.extractApp(dmg);
      if (!mounted) return;

      // 从这里开始进程会退出；界面上先显示「正在重启」。
      await _service.installAndRestart(newApp);
    } catch (e) {
      if (!mounted) return;
      if (e is DioException && CancelToken.isCancel(e)) {
        state = state.copyWith(stage: UpdateStage.available);
        return;
      }
      state = state.copyWith(
        stage: UpdateStage.failed,
        error: e is UpdateException
            ? e.message
            : DeckStrings.current.updateFailed(e),
      );
    }
  }

  void cancel() {
    _cancelToken?.cancel();
    _cancelToken = null;
    if (mounted) state = state.copyWith(stage: UpdateStage.available);
  }
}

final updateServiceProvider = Provider<UpdateService>((ref) => UpdateService());

final updateControllerProvider =
    StateNotifierProvider<UpdateController, UpdateState>((ref) {
  return UpdateController(
    ref.watch(updateServiceProvider),
    onAvailable: (release) => unawaited(_announceUpdate(release, ref)),
  );
});

/// 查到新版本 → 应用内浮层提示一次（同一个版本只提示一次）。
///
/// 不弹对话框：换包要退出应用，得用户自己决定什么时候装；设置页那段「更新」
/// 分组照旧是唯一的操作入口，浮层只负责告诉他「有新版本，点我过去」。
Future<void> _announceUpdate(UpdateRelease release, Ref ref) async {
  const key = 'update.notified.version';
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(key) == release.version) return;
    await prefs.setString(key, release.version);
  } catch (_) {
    // 记不住提示过没提示过就照常提示，总比静默不提示强。
  }
  final strings = DeckStrings.current;
  DeckLog.instance.info('update', 'available ${release.version} → in-app notice');
  ref.read(inAppNoticeProvider.notifier).push(
        title: strings.updateNoticeTitle(release.version),
        body: strings.updateNoticeBody,
        action: InAppNoticeAction.settings,
      );
}
