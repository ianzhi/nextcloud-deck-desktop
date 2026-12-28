// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/lock_password.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';

/// 为什么锁上了。只影响界面那一行说明，不参与任何判断。
enum LockReason {
  /// 本次启动第一次显示界面。
  startup,

  /// 空闲到点了。
  idle,

  /// 用户自己点的「立即锁定」。
  manual,

  /// 换了账号：不能让下一个人的界面继承上一个人的解锁状态。
  accountChanged,
}

/// 一次解锁尝试的结果。界面据此决定显示哪一行红字。
enum LockFailure {
  /// 密码不对，还能继续试。
  wrongPassword,

  /// 冷却中（连错太多次）。
  coolingDown,

  /// 账号密码校验没过。
  credentialRejected,

  /// 账号密码需要联网验证，但连不上服务器。
  credentialsOffline,

  /// 还没设密码，密码解锁走不通。
  noPassword,
}

class LockStatus {
  const LockStatus({
    this.locked = false,
    this.reason = LockReason.startup,
    this.failures = 0,
    this.cooldownUntil,
    this.cooldownRound = 0,
    this.busy = false,
    this.failure,
  });

  final bool locked;

  final LockReason reason;

  /// 这一轮连续输错了几次（解锁成功或重新锁定时清零）。
  final int failures;

  /// 冷却到什么时候；null 表示没在冷却。
  final DateTime? cooldownUntil;

  /// 已经进过几次冷却。决定下一次冷却多长。
  final int cooldownRound;

  /// 正在校验（密码哈希要几百毫秒），按钮转圈、输入框不再接受回车。
  final bool busy;

  final LockFailure? failure;

  /// 连错几次后开始冷却。
  static const int failuresBeforeCooldown = 5;

  /// 一轮里还剩几次机会；冷却中返回 0。
  int get remainingAttempts =>
      (failuresBeforeCooldown - failures).clamp(0, failuresBeforeCooldown);

  bool get cooling => cooldownUntil != null;

  /// 冷却剩余秒数（向上取整），给按钮上的倒计时用。
  int cooldownSeconds(DateTime now) {
    final until = cooldownUntil;
    if (until == null) return 0;
    final left = until.difference(now).inMilliseconds;
    return left <= 0 ? 0 : (left / 1000).ceil();
  }

  LockStatus copyWith({
    bool? locked,
    LockReason? reason,
    int? failures,
    DateTime? cooldownUntil,
    bool clearCooldown = false,
    int? cooldownRound,
    bool? busy,
    LockFailure? failure,
    bool clearFailure = false,
  }) =>
      LockStatus(
        locked: locked ?? this.locked,
        reason: reason ?? this.reason,
        failures: failures ?? this.failures,
        cooldownUntil:
            clearCooldown ? null : (cooldownUntil ?? this.cooldownUntil),
        cooldownRound: cooldownRound ?? this.cooldownRound,
        busy: busy ?? this.busy,
        failure: clearFailure ? null : (failure ?? this.failure),
      );
}

/// 锁屏状态机。
///
/// 三种锁：启动锁（有账号就锁一次）、空闲锁（按设置里的分钟数）、手动锁。
/// 解锁只有三条路：锁屏密码、生物认证、账号密码强解锁。
///
/// 这里刻意不碰 UI：界面只读 [LockStatus]、调方法，文案在界面层按当前语言拼，
/// 免得状态里存死一串中文。
class LockController extends StateNotifier<LockStatus> {
  LockController(this._ref) : super(const LockStatus()) {
    _idleTimer = Timer.periodic(const Duration(seconds: 10), (_) => _checkIdle());
  }

  final Ref _ref;
  Timer? _idleTimer;

  /// 最后一次「用户在应用里动手」的时刻。锁屏期间的输入不算——
  /// 否则别人在锁屏上乱敲键盘会把自动锁的时间一直往后推。
  DateTime _lastActivity = DateTime.now();

  /// 本次进程是否已经解锁过。用来判断启动锁要不要真的弹。
  bool _unlockedThisSession = false;

  /// 冷却阶梯：第 5 次输错后 10 秒，之后每次翻倍，最长 5 分钟。
  static const List<int> _cooldownSeconds = [10, 30, 60, 120, 300];

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }

  /// 首帧之后调一次：有密码就按「启动锁」的规矩锁上。
  Future<void> start() async {
    final settings = await _ref.read(settingsProvider.future);
    if (!_shouldLockFor(settings)) return;
    if (_unlockedThisSession) return;
    _set(state.copyWith(locked: true, reason: LockReason.startup));
    _syncNativeLock(true);
  }

  /// 首帧之前就把「这次启动要不要锁」定下来。
  ///
  /// 用已经读到的设置直接判，不 await：放在 runApp 之前调，第一帧画出来的
  /// 就是锁屏，不会先闪一下看板再盖上去。
  void primeStartup(DeckSettings settings) {
    if (!_shouldLockFor(settings)) return;
    _set(state.copyWith(locked: true, reason: LockReason.startup));
    _syncNativeLock(true);
  }

  /// 设置变了（开关关掉、密码重设）就重算一次；锁屏期间改设置不该解锁。
  Future<void> settingsChanged() async {
    final settings = await _ref.read(settingsProvider.future);
    if (!settings.lockEnabled || !settings.hasLockPassword) {
      // 用户把锁屏关了（或在别处清了密码）：正在显示的锁要撤掉，
      // 否则会出现「关掉了开关却还在锁屏」的死角。
      if (state.locked) {
        _set(state.copyWith(locked: false, clearFailure: true));
        _syncNativeLock(false);
      }
    }
  }

  bool _shouldLockFor(DeckSettings settings) =>
      settings.lockEnabled && settings.hasLockPassword && settings.hasAccounts;

  /// 指针/键盘动一下就记一笔。锁屏时不计。
  void noteActivity() {
    if (state.locked) return;
    _lastActivity = DateTime.now();
  }

  /// 切账号、登录新账号时调用：换人就得重新验证，不能继承上一个人的解锁。
  Future<void> lockForAccountChange() async {
    final settings = await _ref.read(settingsProvider.future);
    if (!_shouldLockFor(settings)) return;
    _lockNow(LockReason.accountChanged);
  }

  void lockNow() {
    final settings = _ref.read(settingsProvider).valueOrNull;
    if (settings == null || !_shouldLockFor(settings)) return;
    _lockNow(LockReason.manual);
  }

  void _lockNow(LockReason reason) {
    _set(state.copyWith(
      locked: true,
      reason: reason,
      failures: 0,
      cooldownRound: 0,
      clearCooldown: true,
      clearFailure: true,
    ));
    _syncNativeLock(true);
    DeckLog.instance.info('lock', 'locked（${reason.name}）');
  }

  Future<void> _checkIdle() async {
    if (state.locked) return;
    final settings = _ref.read(settingsProvider).valueOrNull;
    if (settings == null || !_shouldLockFor(settings)) return;
    final minutes = settings.lockIdle.minutes;
    if (minutes <= 0) return;
    if (DateTime.now().difference(_lastActivity) >= Duration(minutes: minutes)) {
      _lockNow(LockReason.idle);
    }
  }

  // ------------------------------------------------------------- 解锁：密码

  Future<bool> unlockWithPassword(String password) async {
    if (state.busy) return false;
    if (_cooling()) {
      _set(state.copyWith(failure: LockFailure.coolingDown));
      return false;
    }
    final settings = await _ref.read(settingsProvider.future);
    final hash = settings.lockPasswordHash;
    if (hash == null || hash.isEmpty) {
      _set(state.copyWith(failure: LockFailure.noPassword));
      return false;
    }
    _set(state.copyWith(busy: true, clearFailure: true));
    var ok = false;
    try {
      ok = await LockPassword.verify(password, hash);
    } catch (e) {
      DeckLog.instance.warn('lock', '密码校验出错：$e');
    }
    if (!mounted) return false;
    if (ok) {
      _unlock();
      return true;
    }
    _registerFailure(LockFailure.wrongPassword);
    return false;
  }

  // ------------------------------------------------------------- 解锁：生物

  /// 生物认证。它不参与冷却：手指按下去是本人就是本人，不该被密码输错牵连。
  Future<bool> unlockWithBiometric() async {
    if (state.busy) return false;
    final service = _ref.read(biometricProvider);
    if (!service.available) return false;
    final settings = _ref.read(settingsProvider).valueOrNull;
    if (settings == null || !settings.lockBiometric) return false;
    _set(state.copyWith(busy: true, clearFailure: true));
    final ok = await service.authenticate();
    if (!mounted) return false;
    _set(state.copyWith(busy: false));
    if (ok) _unlock();
    return ok;
  }

  // ------------------------------------------------------- 解锁：账号密码强行

  /// 账号密码强解锁。
  ///
  /// 顺序是「本机优先」：先跟这台机器上已经存着的应用密码比一遍，对上就开——
  /// 断网、服务器挂了也进得去。本机没有这个账号的凭据（或者对不上）才联网
  /// 拿候选密码去问一次服务器。这也顺带说明为什么它可用：应用密码本来就在本机。
  Future<bool> unlockWithCredentials(
    String accountId,
    String password,
  ) async {
    if (state.busy) return false;
    if (_cooling()) {
      _set(state.copyWith(failure: LockFailure.coolingDown));
      return false;
    }
    final settings = await _ref.read(settingsProvider.future);
    DeckAccount? account;
    for (final a in settings.accounts) {
      if (a.id == accountId) account = a;
    }
    if (account == null) {
      _set(state.copyWith(failure: LockFailure.credentialRejected));
      return false;
    }
    _set(state.copyWith(busy: true, clearFailure: true));

    final local = account.appPassword.isNotEmpty &&
        password.isNotEmpty &&
        password == account.appPassword;
    if (local) {
      if (!mounted) return false;
      _unlock();
      return true;
    }

    final online = await _verifyOnline(account, password);
    if (!mounted) return false;
    if (online == null) {
      _set(state.copyWith(busy: false, failure: LockFailure.credentialsOffline));
      return false;
    }
    if (online) {
      _unlock();
      return true;
    }
    _registerFailure(LockFailure.credentialRejected);
    return false;
  }

  /// 拿「用户名 + 候选密码」问一次服务器。
  ///
  /// 返回 true 通过、false 被拒、null 没问成（网络/超时/服务器 5xx）——三种
  /// 结论不能混：只有「被拒」才该记一次失败，连不上不该惩罚用户。
  Future<bool?> _verifyOnline(DeckAccount account, String password) async {
    if (password.isEmpty) return false;
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 6),
        headers: {
          'Authorization':
              DeckClientBase.basicAuthHeader(account.username, password),
          'OCS-APIRequest': 'true',
          'Accept': 'application/json',
        },
        // 401 要当成结论拿到手，不要抛成网络错误。
        validateStatus: (code) => code != null && code < 500,
      ),
    );
    try {
      final resp = await dio.get<dynamic>(
        '${account.baseUrl}/ocs/v2.php/cloud/user',
        queryParameters: {'format': 'json'},
      );
      final code = resp.statusCode ?? 0;
      if (code == 200) return true;
      if (code == 401 || code == 403) return false;
      return null;
    } catch (e) {
      DeckLog.instance.warn('lock', '账号强解锁联网校验失败：$e');
      return null;
    } finally {
      dio.close(force: true);
    }
  }

  // --------------------------------------------------------------- 内部

  bool _cooling() {
    final until = state.cooldownUntil;
    if (until == null) return false;
    if (until.isAfter(DateTime.now())) return true;
    // 冷却到点了：撤掉它，但不重置失败次数——再错一次还要接着冷却。
    _set(state.copyWith(clearCooldown: true));
    return false;
  }

  void _registerFailure(LockFailure kind) {
    final failures = state.failures + 1;
    final needsCooldown = failures % LockStatus.failuresBeforeCooldown == 0;
    if (!needsCooldown) {
      _set(state.copyWith(
        busy: false,
        failures: failures,
        failure: kind,
      ));
      return;
    }
    final round = state.cooldownRound;
    final seconds = _cooldownSeconds[round.clamp(0, _cooldownSeconds.length - 1)];
    _set(state.copyWith(
      busy: false,
      failures: failures,
      cooldownRound: round + 1,
      cooldownUntil: DateTime.now().add(Duration(seconds: seconds)),
      failure: LockFailure.coolingDown,
    ));
    DeckLog.instance.info('lock', '输错 $failures 次，冷却 ${seconds}s');
  }

  /// 统一的 state 写入口：容器已经销毁（测试里常见）时不再写，
  /// 免得异步回调回来撞上「Tried to use after dispose」。
  void _set(LockStatus next) {
    if (!mounted) return;
    state = next;
  }

  void _unlock() {
    _unlockedThisSession = true;
    _lastActivity = DateTime.now();
    _set(state.copyWith(
      locked: false,
      busy: false,
      failures: 0,
      cooldownRound: 0,
      clearCooldown: true,
      clearFailure: true,
    ));
    _syncNativeLock(false);
    DeckLog.instance.info('lock', 'unlocked');
  }

  /// 把锁定状态交给原生层。
  ///
  /// Flutter 收不到 macOS 菜单快捷键（⌘Q / ⌘W / ⌘M / ⌘H 是 NSMenu 直接处理的，
  /// 不进引擎），所以「锁屏时什么都不让动」这件事必须原生也知情：那边据此
  /// 取消退出、拦住关窗、禁用菜单项。其它平台没有这个方法，忽略即可。
  void _syncNativeLock(bool locked) {
    final service = _ref.read(biometricProvider);
    unawaited(service.setNativeLock(locked));
  }
}
