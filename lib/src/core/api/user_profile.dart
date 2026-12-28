// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

/// 用户资料、在线状态、头像。
///
/// 这三块的宿主不是 Deck，而是 Nextcloud 本体：
/// - 资料：`/ocs/v2.php/cloud/user`（只读，改要密码确认，应用密码过不了）
/// - 状态：`user_status` 应用的 `/ocs/v2.php/apps/user_status/api/v1/...`
/// - 头像：`/index.php/avatar/`，上传/删除要网页那套 CSRF 令牌 + cookie 会话
mixin DeckUserProfileApi on DeckClientBase {
  String _ocsRoot(String path) => '$baseUrl/ocs/v2.php$path';

  /// 个人资料快照。字段很全（邮箱、电话、地址、社交、配额、最后登录……），
  /// 客户端只负责展示，不尝试写回（见类注释）。
  Future<UserProfile> fetchUserProfile() async {
    final res = await _guard(
      () => _dio.get<dynamic>(
        _ocsRoot('/cloud/user'),
        queryParameters: {'format': 'json'},
      ),
      path: '/cloud/user',
    );
    final data = _unwrapOcs(res.data);
    if (data is! Map) {
      throw DeckException(DeckStrings.current.errorBadPayload);
    }
    return UserProfile.fromJson(Map<String, dynamic>.from(data));
  }

  // ------------------------------------------------------------ 在线状态

  Future<UserStatus> fetchUserStatus() async {
    final res = await _guard(
      () => _dio.get<dynamic>(
        _ocsRoot('/apps/user_status/api/v1/user_status'),
        queryParameters: {'format': 'json'},
      ),
      path: '/apps/user_status/api/v1/user_status',
    );
    final data = _unwrapOcs(res.data);
    if (data is! Map) {
      throw DeckException(DeckStrings.current.errorBadPayload);
    }
    return UserStatus.fromJson(Map<String, dynamic>.from(data));
  }

  /// 换在线状态。四档之外的值服务器会 400，所以只在 [UserPresenceX.selectable]
  /// 里取值。
  Future<void> setPresence(UserPresence presence) {
    return _formPut(
      '/apps/user_status/api/v1/user_status/status',
      {'statusType': presence.wire},
    );
  }

  /// 设置状态消息（正文 + 可选 emoji + 可选自动清除时间）。
  ///
  /// `clearAt` 不传表示「一直挂着」；传空串服务器会 400（"ClearAt is in the
  /// past"），所以这里只在真有时间点时才带上。
  Future<void> setStatusMessage({
    required String message,
    String? icon,
    DateTime? clearAt,
  }) {
    final fields = <String, String>{'message': message};
    final emoji = icon?.trim();
    if (emoji != null && emoji.isNotEmpty) fields['statusIcon'] = emoji;
    if (clearAt != null) {
      fields['clearAt'] = '${clearAt.millisecondsSinceEpoch ~/ 1000}';
    }
    return _formPut(
        '/apps/user_status/api/v1/user_status/message/custom', fields);
  }

  /// 清掉状态消息（状态本身不动）。
  Future<void> clearStatusMessage() async {
    await _guard(
      () => _dio.delete<dynamic>(
        _ocsRoot('/apps/user_status/api/v1/user_status/message'),
        options: Options(headers: const {'Accept': 'application/json'}),
      ),
      path: '/apps/user_status/api/v1/user_status/message',
      method: 'DELETE',
      ocs: true,
    );
  }

  /// 在线状态这几个接口只认表单编码；全局默认是 JSON，这里逐次覆盖。
  Future<void> _formPut(String path, Map<String, String> fields) async {
    await _guard(
      () => _dio.put<dynamic>(
        _ocsRoot(path),
        data: fields,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          headers: const {'Accept': 'application/json'},
        ),
      ),
      path: path,
      method: 'PUT',
      ocs: true,
    );
  }

  // ---------------------------------------------------------------- 头像

  /// 上传自定义头像。
  ///
  /// 走的是网页端那条路（`POST /index.php/avatar/`）：要带一次
  /// `requesttoken`，而且必须和抓令牌时**同一个 cookie 会话**，
  /// 字段名固定 `files[]`（实测别的名字直接 400）。图片本身之外不带任何数据。
  Future<void> uploadAvatar(
    Uint8List bytes, {
    required String filename,
  }) async {
    final session = await _openWebSession();
    final form = FormData.fromMap({
      'files[]': MultipartFile.fromBytes(bytes, filename: filename),
    });
    final res = await _guard(
      () => _dio.post<dynamic>(
        '$baseUrl/index.php/avatar/',
        data: form,
        options: Options(
          headers: {
            'requesttoken': session.token,
            'Cookie': session.cookie,
            'Accept': 'application/json',
          },
        ),
      ),
      path: '/avatar',
      method: 'POST',
    );
    _ensureAvatarOk(res.data);
  }

  /// 删除自定义头像，服务器会退回生成头像（字母/图案）。
  Future<void> deleteAvatar() async {
    final session = await _openWebSession();
    final res = await _guard(
      () => _dio.delete<dynamic>(
        '$baseUrl/index.php/avatar/',
        options: Options(
          headers: {
            'requesttoken': session.token,
            'Cookie': session.cookie,
            'Accept': 'application/json',
          },
        ),
      ),
      path: '/avatar',
      method: 'DELETE',
    );
    _ensureAvatarOk(res.data);
  }

  /// 头像接口即使失败也常回 200，靠 body 里的 `status` 分辨。
  static void _ensureAvatarOk(Object? data) {
    if (data is Map && data['status'] == 'error') {
      throw DeckException(
        (data['data'] is Map ? (data['data'] as Map)['message'] : null)
                ?.toString() ??
            DeckStrings.current.errorServerRejected,
      );
    }
  }

  /// 打开一次网页会话，取出 CSRF 令牌和 cookie。
  ///
  /// 只在用户明确点「上传 / 恢复默认」时调用，启动与进页面都不碰。
  Future<_WebSession> _openWebSession() async {
    final res = await _guard(
      () => _dio.get<String>(
        '$baseUrl/index.php/settings/user',
        options: Options(
          responseType: ResponseType.plain,
          headers: const {'Accept': 'text/html'},
        ),
      ),
      path: '/settings/user',
    );
    final html = res.data ?? '';
    final token =
        RegExp('data-requesttoken="([^"]+)"').firstMatch(html)?.group(1) ?? '';
    final cookies = <String>[];
    final raw = res.headers['set-cookie'];
    if (raw != null) {
      for (final line in raw) {
        final head = line.split(';').first.trim();
        if (head.contains('=')) cookies.add(head);
      }
    }
    if (token.isEmpty || cookies.isEmpty) {
      throw DeckException(DeckStrings.current.avatarSessionRejected);
    }
    return _WebSession(token: token, cookie: cookies.join('; '));
  }
}

/// 一次性网页会话：CSRF 令牌 + 拼好的 Cookie 头。
class _WebSession {
  const _WebSession({required this.token, required this.cookie});

  final String token;
  final String cookie;
}
