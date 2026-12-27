// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/login_flow.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

/// 登录流程的状态机，两个界面各自渲染不同的样子：
/// 首次启动是整页的欢迎/登录页，设置页里是紧凑的「添加账号」区块。
///
/// 这里只管流程（起 Login Flow、轮询、手动兜底、报错），不碰任何界面，
/// 也不直接把账号写进配置——落库由调用方通过 [onLogin] / [onManual] 决定。
class LoginController extends ChangeNotifier {
  LoginController({
    required this.onLogin,
    required this.onManual,
  });

  /// Login Flow 拿到凭据后要做的事（一般是写账号 + 切到看板）。
  final Future<void> Function(LoginFlowCredentials creds) onLogin;

  /// 手动填应用密码后要做的事。
  final Future<void> Function({
    required String baseUrl,
    required String username,
    required String appPassword,
  }) onManual;

  final TextEditingController url = TextEditingController();
  final TextEditingController user = TextEditingController();
  final TextEditingController pass = TextEditingController();

  /// 正在起流程 / 正在保存账号。
  bool busy = false;

  /// 浏览器已经打开，等着用户点「授权」。
  bool waiting = false;

  /// 手动填应用密码的表单展开着。
  bool manual = false;

  String? error;

  LoginFlowSession? session;

  Timer? _poller;
  DateTime? _startedAt;
  bool _polling = false;
  bool _disposed = false;

  static const _pollInterval = Duration(seconds: 2);
  static const _pollTimeout = Duration(minutes: 5);

  void _update(VoidCallback change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  void toggleManual() => _update(() {
        manual = !manual;
        error = null;
      });

  void reset() {
    _poller?.cancel();
    url.clear();
    user.clear();
    pass.clear();
    _update(() {
      session = null;
      waiting = false;
      busy = false;
      manual = false;
      error = null;
    });
  }

  Future<void> startBrowserLogin() async {
    if (url.text.trim().isEmpty) {
      _update(() => error = DeckStrings.current.loginNeedServer);
      return;
    }
    _update(() {
      busy = true;
      error = null;
    });
    try {
      final flow = NextcloudLoginFlow(serverUrl: url.text);
      final started = await flow.start();
      final opened = await launchUrl(
        started.loginUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        throw DeckException(
            DeckStrings.current.loginOpenBrowserFailed('${started.loginUrl}'));
      }
      _update(() {
        session = started;
        waiting = true;
        busy = false;
        _startedAt = DateTime.now();
      });
      _startPolling(flow, started);
    } on DeckException catch (e) {
      _update(() {
        busy = false;
        error = e.message;
      });
    } catch (e) {
      _update(() {
        busy = false;
        error = DeckStrings.current.loginConnectFailed(e);
      });
    }
  }

  void _startPolling(NextcloudLoginFlow flow, LoginFlowSession started) {
    _poller?.cancel();
    _poller = Timer.periodic(_pollInterval, (timer) async {
      if (_polling) return;
      _polling = true;
      try {
        final at = _startedAt;
        if (at != null && DateTime.now().difference(at) > _pollTimeout) {
          timer.cancel();
          _update(() {
            waiting = false;
            error = DeckStrings.current.loginAuthTimeout;
          });
          return;
        }
        final creds = await flow.poll(started);
        if (creds != null) {
          timer.cancel();
          await _finish(creds);
        }
      } on DeckException catch (e) {
        timer.cancel();
        _update(() {
          waiting = false;
          error = e.message;
        });
      } finally {
        _polling = false;
      }
    });
  }

  Future<void> _finish(LoginFlowCredentials creds) async {
    _update(() {
      waiting = false;
      error = null;
      busy = true;
    });
    try {
      await onLogin(creds);
      if (_disposed) return;
      _poller?.cancel();
      url.clear();
      user.clear();
      pass.clear();
      _update(() {
        session = null;
        busy = false;
        manual = false;
      });
    } catch (e) {
      _update(() {
        busy = false;
        error = DeckStrings.current.loginSavedButFailed(e);
      });
    }
  }

  void cancel() {
    _poller?.cancel();
    _update(() {
      waiting = false;
      session = null;
    });
  }

  Future<void> reopenBrowser() async {
    final started = session;
    if (started == null) return;
    await launchUrl(started.loginUrl, mode: LaunchMode.externalApplication);
  }

  Future<void> saveManual() async {
    final baseUrl = DeckClientBase.normalizeBaseUrl(url.text);
    final username = user.text.trim();
    final password = pass.text;
    if (baseUrl.isEmpty || username.isEmpty || password.isEmpty) {
      _update(() => error = DeckStrings.current.loginFieldsRequired);
      return;
    }
    _update(() {
      busy = true;
      error = null;
    });
    try {
      await onManual(
        baseUrl: baseUrl,
        username: username,
        appPassword: password,
      );
      if (_disposed) return;
      url.clear();
      user.clear();
      pass.clear();
      _update(() {
        busy = false;
        manual = false;
      });
    } catch (e) {
      _update(() {
        busy = false;
        error = DeckStrings.current.loginSaveFailed(e);
      });
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _poller?.cancel();
    url.dispose();
    user.dispose();
    pass.dispose();
    super.dispose();
  }
}
