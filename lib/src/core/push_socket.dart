// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:flutter_nc_deck/src/core/deck_log.dart';

/// 连 Nextcloud 的 `notify_push` 长连接（纯 Dart，无平台插件）。
///
/// 协议（照 [notify_push] 前端客户端的实现来）：
/// 1. WebSocket 连到 capabilities 里的 `endpoints.websocket`，不带任何参数；
/// 2. open 后先发一条**空消息**，再把 pre_auth 拿到的 token 发过去；
/// 3. 服务端回文本 `authenticated` 表示握手完成；
/// 4. 之后发 `listen <事件名>` 订阅；事件到的时候服务端发 `"<事件名> <json>"`。
///
/// 注意第 2 步的空消息不是多余的：不带它，服务端不会进入读 token 的状态，
/// 20 秒后直接丢一条 `Authentication timeout`。
class PushSocket {
  PushSocket({
    required this.websocketUrl,
    required this.tokenProvider,
    this.events = const ['notify_notification'],
    this.onEvent,
    this.onStateChanged,
    WebSocketChannel Function(Uri uri)? connect,
  }) : _connect = connect ?? WebSocketChannel.connect;

  /// `wss://host/push/ws`，取自 capabilities，不自己拼。
  final String websocketUrl;

  /// 每次（重）连都重新要一个 token：pre_auth 的 token 用一次就废。
  final Future<String?> Function() tokenProvider;

  /// 要订阅的事件名。
  final List<String> events;

  /// 收到订阅事件时回调（同名多条也只回调事件名）。
  final void Function(String event)? onEvent;

  /// 连接状态变化：true 表示已 `authenticated`。
  final void Function(bool connected)? onStateChanged;

  final WebSocketChannel Function(Uri uri) _connect;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _retry;
  bool _disposed = false;
  bool _connected = false;
  int _failures = 0;

  bool get connected => _connected;

  Future<void> start() async {
    if (_disposed) return;
    await _open();
  }

  Future<void> _open() async {
    _retry?.cancel();
    if (_disposed) return;
    final Uri uri;
    try {
      uri = Uri.parse(websocketUrl);
    } catch (_) {
      return;
    }
    String? token;
    try {
      token = await tokenProvider();
    } catch (e) {
      DeckLog.instance.warn('notify', 'push token 取失败：$e');
    }
    if (token == null || token.isEmpty) {
      _scheduleRetry();
      return;
    }
    if (_disposed) return;

    try {
      final channel = _connect(uri);
      _channel = channel;
      _sub = channel.stream.listen(
        (data) => _onMessage(data),
        onError: (Object e) {
          DeckLog.instance.warn('notify', 'push 连接出错：$e');
          _dropAndRetry();
        },
        onDone: _dropAndRetry,
        cancelOnError: true,
      );
      // 空消息 + token：两帧都要发，顺序不能反。
      channel.sink.add('');
      channel.sink.add(token);
    } catch (e) {
      DeckLog.instance.warn('notify', 'push 连接失败：$e');
      _dropAndRetry();
    }
  }

  void _onMessage(dynamic data) {
    final text = data is String ? data : '${data ?? ''}';
    if (text == 'authenticated') {
      _failures = 0;
      if (!_connected) {
        _connected = true;
        onStateChanged?.call(true);
      }
      for (final event in events) {
        _channel?.sink.add('listen $event');
      }
      return;
    }
    final space = text.indexOf(' ');
    final event = space > 0 ? text.substring(0, space) : text;
    if (events.contains(event)) onEvent?.call(event);
  }

  void _dropAndRetry() {
    if (_connected) {
      _connected = false;
      onStateChanged?.call(false);
    }
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {
      // 已经断开的 socket 再关一次会抛，无所谓。
    }
    _channel = null;
    _scheduleRetry();
  }

  /// 退避重连：1s、2s、4s……最多 60s，别把电池和服务器当敌人。
  void _scheduleRetry() {
    if (_disposed) return;
    _failures = _failures >= 6 ? 6 : _failures + 1;
    final seconds = 1 << (_failures - 1);
    _retry?.cancel();
    _retry = Timer(Duration(seconds: seconds > 60 ? 60 : seconds), _open);
  }

  Future<void> dispose() async {
    _disposed = true;
    _retry?.cancel();
    await _sub?.cancel();
    _sub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {
      // 同上。
    }
    _channel = null;
  }
}
