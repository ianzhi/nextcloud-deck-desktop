// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckNotificationsApi on DeckClientBase {
  // ------------------------------------------------------- 通知与推送

  /// 我这台服务器支持哪些推送能力。
  ///
  /// `notify_push` 是 Nextcloud 的官方推送前端（WebSocket + redis）；没装
  /// 这玩意的实例在 capabilities 里根本不会出现这一项，那就只能轮询。
  Future<PushEndpoints?> fetchPushEndpoints() async {
    try {
      final resp = await _dio.get<dynamic>(
        '$baseUrl/ocs/v2.php/cloud/capabilities',
        queryParameters: {'format': 'json'},
      );
      final data = _unwrapOcs(resp.data);
      final caps = data is Map ? data['capabilities'] : null;
      final push = caps is Map ? caps['notify_push'] : null;
      if (push is! Map) return null;
      final endpoints = push['endpoints'];
      if (endpoints is! Map) return null;
      final ws = (endpoints['websocket'] ?? endpoints['webSocket'] ?? '')
          .toString()
          .trim();
      final preAuth = (endpoints['pre_auth'] ?? endpoints['preAuth'] ?? '')
          .toString()
          .trim();
      if (ws.isEmpty || preAuth.isEmpty) return null;
      return PushEndpoints(websocket: ws, preAuth: preAuth);
    } catch (_) {
      // 能力查询失败不该影响任何主流程，当成「没有推送」。
      return null;
    }
  }

  /// 换一个一次性 token 用于 WebSocket 握手。
  Future<String?> requestPushToken(String preAuthUrl) async {
    try {
      final resp = await _dio.post<dynamic>(
        preAuthUrl,
        options: Options(
          responseType: ResponseType.plain,
          contentType: Headers.textPlainContentType,
        ),
      );
      final text = '${resp.data ?? ''}'.trim();
      return text.isEmpty ? null : text;
    } catch (_) {
      return null;
    }
  }

  /// 拉一遍服务端通知。带 [etag] 时服务器没有新东西会回 304，几乎不花流量。
  ///
  /// 注意客户端全局把 4xx 当异常，所以这里单独放开 304。
  Future<NotificationFeed> fetchNotifications({String? etag}) async {
    final resp = await _dio.get<dynamic>(
      '$baseUrl/ocs/v2.php/apps/notifications/api/v2/notifications',
      queryParameters: {'format': 'json'},
      options: Options(
        headers: etag == null ? null : {'If-None-Match': etag},
        validateStatus: (status) =>
            status != null && (status < 400 || status == 304),
      ),
    );
    final newEtag = resp.headers.value('etag');
    if (resp.statusCode == 304) {
      return NotificationFeed(etag: newEtag ?? etag, notModified: true);
    }
    final data = _unwrapOcs(resp.data);
    final items = <ServerNotification>[];
    if (data is List) {
      for (final raw in data) {
        if (raw is Map) {
          items.add(ServerNotification.fromJson(Map<String, dynamic>.from(raw)));
        }
      }
    }
    return NotificationFeed(items: items, etag: newEtag);
  }

  /// 删掉服务器上的一条通知。
  ///
  /// 通知接口在 `notifications` 应用下（不是 Deck），也没有批量删除的接口，
  /// 只能一条一条删；本地已读状态是另一份账，不受影响。
  Future<void> deleteNotification(int id) async {
    await _guard(
      () => _dio.delete<dynamic>(
        '$baseUrl/ocs/v2.php/apps/notifications/api/v2/notifications/$id',
        queryParameters: {'format': 'json'},
      ),
      path: '/notifications/$id',
      method: 'DELETE',
      ocs: true,
    );
  }

  /// 执行通知上的一个动作（接受 / 拒绝 / 打开）。
  ///
  /// Nextcloud 的动作就是「对 `link` 发一次 `type` 请求」，不带请求体：服务端
  /// 收到后自己处理（加共享、回日程邀请），并把这条通知撤掉。所以成功后调用方
  /// 直接把本地这条删掉即可，不必再拉一遍列表。
  /// [link] 可能是相对路径，按当前服务器地址补齐。
  Future<void> executeNotificationAction(NotificationAction action) async {
    final raw = action.link.trim();
    final url = raw.startsWith('http')
        ? raw
        : '$baseUrl${raw.startsWith('/') ? '' : '/'}$raw';
    final verb = action.type.toUpperCase();
    await _guard(
      () => _dio.request<dynamic>(url, options: Options(method: verb)),
      path: '/notifications/action',
      method: verb,
      ocs: true,
    );
  }
}
