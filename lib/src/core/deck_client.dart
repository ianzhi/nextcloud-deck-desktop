// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/server_notifications.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';

part 'api/notifications.dart';
part 'api/boards.dart';
part 'api/board_config.dart';
part 'api/acl.dart';
part 'api/labels.dart';
part 'api/stacks.dart';
part 'api/cards.dart';
part 'api/comments.dart';
part 'api/activity_attachments.dart';
part 'api/session.dart';
part 'api/import.dart';
part 'api/participants.dart';
part 'api/attachments.dart';

/// 评论正文长度上限。Deck 服务端按 1000 字校验，超了直接 400。
const int deckCommentMaxLength = 1000;

/// 评论分页大小。服务端默认 50，翻页时偏移也按这个步长走。
const int deckCommentPageSize = 50;

/// 活动流的每一页条数。Deck 的活动接口只认 `since` / `limit`，没有 offset，
/// 所以"更早"只能靠放大 `limit` 重拉（见 `_ActivitySection`）。
const int deckActivityPageSize = 60;

/// 304：服务器说本地那份还有效。
///
/// 不是错误，但走的是「异常」这条路——调用方手里已经有缓存，拿它继续用即可。
class DeckNotModified implements Exception {
  const DeckNotModified();

  @override
  String toString() => 'DeckNotModified';
}

/// ETag 台账：按 key（板清单 / 单板 / 列清单）记最后一次拿到的 etag。
///
/// 内存一份让它当次会话立刻生效；[attach] 挂上落盘读写后跨启动也能用
/// （存在本地库的 `meta` 表里，按账号分库，天然不串账号）。
class EtagCache {
  final Map<String, String> _mem = {};
  Future<String?> Function(String key)? _load;
  Future<void> Function(String key, String etag)? _save;

  void attach({
    required Future<String?> Function(String key) load,
    required Future<void> Function(String key, String etag) save,
  }) {
    _load = load;
    _save = save;
  }

  Future<String?> read(String key) async {
    final hit = _mem[key];
    if (hit != null && hit.isNotEmpty) return hit;
    final stored = await _load?.call(key);
    if (stored != null && stored.isNotEmpty) _mem[key] = stored;
    return stored;
  }

  Future<void> write(String key, String? etag) async {
    if (etag == null || etag.isEmpty) return;
    _mem[key] = etag;
    await _save?.call(key, etag);
  }

  /// 换了账号 / 服务器时清空，避免拿别人的 etag 去换 304。
  void clear() => _mem.clear();
}

/// Deck API 统一异常。UI 直接展示 [message] 即可。
class DeckException implements Exception {
  DeckException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  /// 5xx：服务器自己出问题（网关 502、后端 503/504 都算）。
  ///
  /// 和断网区分开：网络是通的，只是对面答不上来。读操作照样退回本地缓存，
  /// 但用户要知道「不是你的网，是对面挂了」。
  bool get isServerUnavailable => (statusCode ?? 0) >= 500;

  @override
  String toString() => message;
}

/// 401：账号凭证失效（改了密码、撤销了应用密码、会话被清）。
///
/// 和普通错误分开：这不是「这一次没成功」，而是「这个账号往后每一次都不会
/// 成功」。收到它就该停掉后台重试与长连接，让界面统一提示重新登录，而不是
/// 让每个操作各自报一遍认证失败。
class DeckAuthException extends DeckException {
  DeckAuthException(super.message) : super(statusCode: 401);
}

/// 409：卡片在别处被改过，[lastModified] 已过期。
class DeckConflictException extends DeckException {
  DeckConflictException(super.message) : super(statusCode: 409);
}

/// 连不上服务器（断网、服务没起、DNS 失败……）。
///
/// 和普通错误区分开：这代表「这次没成功但可以稍后重试」，写操作会被放进
/// 离线队列，读操作则退回本地缓存。
class DeckOfflineException extends DeckException {
  DeckOfflineException(this.op)
      : super(DeckStrings.current.errorOfflineLocalCache);

  /// 被拦下来的那次请求，网络恢复后原样重放。
  final PendingOp op;
}

/// `notify_push` 暴露的两个端点，原样取自 capabilities。
class PushEndpoints {
  const PushEndpoints({required this.websocket, required this.preAuth});

  final String websocket;
  final String preAuth;
}

/// 服务端版本：Nextcloud 本体和 Deck 应用各一份，拿不到的字段是 null。
class ServerVersions {
  const ServerVersions({this.nextcloud, this.deck});

  /// 例如 `35.0.4`。
  final String? nextcloud;

  /// 例如 `1.19.3`。
  final String? deck;

  bool get isEmpty => nextcloud == null && deck == null;
}

/// Nextcloud Deck REST 客户端（API v1.0），覆盖看板 / 列 / 卡片三层增删改查。
///
/// 三个必须注意的地方：
/// 1. 每个请求都要带 `OCS-APIRequest: true`，不带直接 401，很容易被误判成密码错；
/// 2. 更新卡片必须回传 `lastModified`，不匹配返回 409；
/// 3. 更新是「全量覆盖」，所以每次把卡片当前字段一起发出去，避免把 description 清空。
abstract class DeckClientBase {
  DeckClientBase({
    required String baseUrl,
    required this.username,
    required String appPassword,
    Dio? dio,
    Duration timeout = const Duration(seconds: 15),
    EtagCache? etags,
  })  : baseUrl = normalizeBaseUrl(baseUrl),
        etags = etags ?? EtagCache(),
        _dio = dio ?? Dio() {
    _dio.options
      ..connectTimeout = timeout
      ..receiveTimeout = timeout
      ..sendTimeout = timeout
      ..followRedirects = true
      ..headers = {
        // Nextcloud 的「应用密码 / 设备」列表直接显示这个 UA。
        'User-Agent': appUserAgent,
        'OCS-APIRequest': 'true',
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization':
            'Basic ${base64Encode(utf8.encode('$username:$appPassword'))}',
      };
    // 401/409 等要由我们自己映射成可读错误，所以只放过 2xx/3xx。
    _dio.options.validateStatus = (status) => status != null && status < 400;
    // 每个请求记一行日志：方法 + 路径 + 状态码 + 耗时（不记 query/body，
    // 那里可能带凭据或卡片正文）。
    _dio.interceptors.add(const _HttpLogInterceptor());
    // 瞬时故障重试：只碰幂等请求，见 [_RetryInterceptor]。
    _dio.interceptors.add(_RetryInterceptor(_dio));
  }

  final String baseUrl;
  final String username;
  final Dio _dio;

  /// 断开连接池：账号被移除 / 被 LRU 挤出去时调用。
  /// 收到 401 时通知外面「这个账号的凭证失效了」。
  ///
  /// 客户端本身不认识 Riverpod，也不该认识：它只负责报告事实，由 provider
  /// 层决定停掉什么、界面决定怎么提示。
  void Function()? onUnauthorized;

  void close() => _dio.close(force: true);

  /// 条件请求用的 ETag 台账（板清单、单板各一条）。
  final EtagCache etags;

  /// 允许用户直接粘贴 `.../index.php/apps/deck/` 或带结尾斜杠的地址。
  static String normalizeBaseUrl(String input) {
    var url = input.trim();
    if (url.isEmpty) return url;
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    url = url.split('#').first.split('?').first;
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    const suffixes = ['/index.php/apps/deck', '/apps/deck', '/index.php'];
    for (final suffix in suffixes) {
      if (url.endsWith(suffix)) {
        url = url.substring(0, url.length - suffix.length);
        break;
      }
    }
    return url;
  }

  String _api(String path) => '$baseUrl/index.php/apps/deck/api/v1.0$path';

  /// 附件列表的 v1.1 路由。v1.0 的 `getAll` 会把结果过滤成只剩 `deck_file`，
  /// 分享挂载（share_type=12）的 `file` 附件在那边永远读不到。
  String _apiV11(String path) => '$baseUrl/index.php/apps/deck/api/v1.1$path';

  /// Deck 有一组老的、**不在** `api/v1.0` 下的路由（列的排序就在这里），
  /// 前缀是 `/index.php/apps/deck`，路径里没有 api 版本段。
  String _legacy(String path) => '$baseUrl/index.php/apps/deck$path';

  /// 评论、附件（OCS 版）、session 这些在 Deck 的 `ocs` 路由组里，
  /// 前缀是 `/ocs/v2.php/apps/deck/api/v1.0`，不是 `/index.php/apps/deck/...`。
  String _ocs(String path) => '$baseUrl/ocs/v2.php/apps/deck/api/v1.0$path';

  /// 活动的提供方是 Nextcloud 的 activity 应用，不在 Deck 里。
  String _activityApi(String path) =>
      '$baseUrl/ocs/v2.php/apps/activity/api/v2/activity$path';

  /// OCS 响应外面包着一层 `{"ocs":{"meta":..., "data":...}}`，取里面的 data。
  dynamic _unwrapOcs(dynamic data) {
    if (data is Map && data['ocs'] is Map) {
      final ocs = data['ocs'] as Map;
      final meta = ocs['meta'];
      if (meta is Map &&
          meta['statuscode'] is num &&
          (meta['statuscode'] as num).toInt() >= 400) {
        throw DeckException(
          (meta['message'] as String?) ??
              DeckStrings.current.errorServerRejected,
          statusCode: (meta['statuscode'] as num).toInt(),
        );
      }
      return ocs['data'];
    }
    return data;
  }

  String boardWebUrl(int boardId) =>
      '$baseUrl/index.php/apps/deck/#/board/$boardId';

  String cardWebUrl(int boardId, int cardId) =>
      '$baseUrl/index.php/apps/deck/#/board/$boardId/card/$cardId';

  /// 用户头像地址。私有实例要求带认证头，请用 [DeckClient.basicAuthHeader]。
  String avatarUrl({int size = 64}) =>
      '$baseUrl/index.php/avatar/${Uri.encodeComponent(username)}/$size';

  static String basicAuthHeader(String username, String appPassword) =>
      'Basic ${base64Encode(utf8.encode('$username:$appPassword'))}';

  /// OCS 里的用户信息：只用来取显示名（账号切换菜单里显示），失败返回 null，
  /// 不影响任何业务数据。
  /// 服务器有没有「看板成员」这个接口。null = 还没试过。
  ///
  /// 有的 Deck 部署根本没挂这个路由（现在这台就每次都回 405），如果不能
  /// 记住这一点，每开一次板就要白跑一次请求加一次握手。
  bool? _boardUsersSupported;

  static String _cleanLabelColor(String color) {
    final hex = color.replaceAll('#', '').trim().toUpperCase();
    if (hex.length == 8) return hex.substring(2);
    if (hex.length == 3) {
      return hex.split('').map((c) => '$c$c').join();
    }
    return hex.padRight(6, '0').substring(0, 6);
  }

  Future<String?> fetchDisplayName() async {
    try {
      final resp = await _dio.get(
        '$baseUrl/ocs/v2.php/cloud/user',
        queryParameters: {'format': 'json'},
      );
      final data = resp.data;
      final map = data is Map ? Map<String, dynamic>.from(data) : null;
      final ocs = map?['ocs'];
      final info = ocs is Map ? ocs['data'] : null;
      if (info is Map) {
        final name = info['displayname'] ?? info['display-name'];
        if (name is String && name.trim().isNotEmpty) return name.trim();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// 服务端版本：Nextcloud 本体和 Deck 应用各自的版本号。
  ///
  /// 取自 `/ocs/v2.php/cloud/capabilities`——同一个接口顺便带回了
  /// `capabilities.deck.version`。拿不到（老版本没暴露、权限不足、离线）就返回
  /// null，调用方按「不知道」显示，不做任何降级推断。
  Future<ServerVersions?> fetchServerVersions() async {
    try {
      final resp = await _dio.get<dynamic>(
        '$baseUrl/ocs/v2.php/cloud/capabilities',
        queryParameters: {'format': 'json'},
      );
      final data = _unwrapOcs(resp.data);
      if (data is! Map) return null;
      final version = data['version'];
      final caps = data['capabilities'];
      final deckCaps = caps is Map ? caps['deck'] : null;
      final versions = ServerVersions(
        nextcloud: _versionString(version),
        deck: deckCaps is Map
            ? _text(deckCaps['version'])
            : null,
      );
      return versions.isEmpty ? null : versions;
    } catch (_) {
      // 版本号只是「关于」页的展示，查不到不该冒泡成错误。
      return null;
    }
  }

  /// Nextcloud 通常在 `version.string` 里给完整版本号；没有就拼 major.minor.micro。
  static String? _versionString(Object? version) {
    if (version is! Map) return null;
    final full = _text(version['string']);
    if (full != null) return full;
    final parts = [version['major'], version['minor'], version['micro']]
        .where((part) => part != null)
        .map((part) => '$part')
        .toList();
    return parts.isEmpty ? null : parts.join('.');
  }

  static String? _text(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  // ---------------------------------------------------------------- 底层

  String _url(
    String path, {
    bool ocs = false,
    bool legacy = false,
    bool v11 = false,
  }) =>
      ocs
          ? _ocs(path)
          : (legacy ? _legacy(path) : (v11 ? _apiV11(path) : _api(path)));

  /// 带 `If-None-Match` 的 GET：命中返回 null（304，本地那份还有效）。
  ///
  /// 304 不在 `_dio` 的全局放行范围里，所以这里单独放开 `validateStatus`，
  /// 跟 `fetchNotifications` 一个路子。200 回来才更新台账里的 etag。
  Future<Response<dynamic>?> _conditionalGet(
    String path, {
    required String key,
    bool ocs = false,
    bool v11 = false,
    Map<String, dynamic>? query,
  }) async {
    final etag = await etags.read(key);
    final res = await _guard(
      () => _dio.get<dynamic>(
        _url(path, ocs: ocs, v11: v11),
        queryParameters: query == null || query.isEmpty ? null : query,
        options: Options(
          headers: etag == null ? null : {'If-None-Match': etag},
          validateStatus: (status) =>
              status != null && (status < 400 || status == 304),
        ),
      ),
      path: path,
      ocs: ocs,
    );
    if (res.statusCode == 304) return null;
    await etags.write(key, res.headers.value('etag'));
    return res;
  }

  Future<dynamic> _get(
    String path, {
    bool ocs = false,
    bool v11 = false,
    Map<String, dynamic>? query,
  }) async {
    final res = await _guard(
      () => _dio.get<dynamic>(_url(path, ocs: ocs, v11: v11),
          queryParameters: query == null || query.isEmpty ? null : query),
      path: path,
      ocs: ocs,
    );
    return res.data;
  }

  Future<dynamic> _post(String path, {Object? body, bool ocs = false}) async {
    final res = await _guard(
        () => _dio.post<dynamic>(_url(path, ocs: ocs), data: body),
        path: path,
        method: 'POST',
        body: body,
        ocs: ocs);
    return res.data;
  }

  Future<dynamic> _put(
    String path, {
    Object? body,
    bool ocs = false,
    bool legacy = false,
    bool v11 = false,
  }) async {
    final res = await _guard(
        () => _dio.put<dynamic>(_url(path, ocs: ocs, legacy: legacy, v11: v11),
            data: body),
        path: path,
        method: 'PUT',
        body: body,
        ocs: ocs,
        legacy: legacy);
    return res.data;
  }

  Future<void> _delete(String path,
      {bool ocs = false, bool v11 = false}) async {
    await _guard(() => _dio.delete<dynamic>(_url(path, ocs: ocs, v11: v11)),
        path: path, method: 'DELETE', ocs: ocs);
  }

  Future<Response<dynamic>> _guard(
    Future<Response<dynamic>> Function() call, {
    String path = '',
    String method = 'GET',
    Object? body,
    bool ocs = false,
    bool legacy = false,
  }) async {
    try {
      return await call();
    } on DioException catch (e) {
      // 连不上服务器时不要当成「请求失败」——上层要把这条写操作排队，
      // 等网络回来再补发，所以这里必须带上原始请求。
      if (_isOffline(e)) {
        throw DeckOfflineException(
          PendingOp(
            method: method,
            path: path,
            body: body is Map ? Map<String, dynamic>.from(body) : null,
            createdAt: DateTime.now(),
            ocs: ocs,
            legacy: legacy,
          ),
        );
      }
      throw _mapError(e);
    }
  }

  /// 没有响应、或者连接层的错误，才算「离线」。
  static bool _isOffline(DioException e) {
    if (e.response != null) return false;
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return true;
      case DioExceptionType.badCertificate:
      case DioExceptionType.badResponse:
      case DioExceptionType.cancel:
        return false;
    }
  }

  /// 重放一条排队中的操作（离线期间攒下的写请求）。
  ///
  /// 409 直接抛 [DeckConflictException]：说明这条操作基于的版本已经过期，
  /// 继续重试也没意义，交给上层提示用户。
  ///
  /// POST 的响应原样返回：新建卡片/列/看板之后，上层要拿服务端给的真 id
  /// 把本地那个临时负数 id 换掉，否则队列里后续对它的改动都会打空。
  Future<dynamic> replay(PendingOp op) async {
    switch (op.method) {
      case 'POST':
        return _post(op.path, body: op.body, ocs: op.ocs);
      case 'PUT':
        return _put(op.path, body: op.body, ocs: op.ocs, legacy: op.legacy);
      case 'DELETE':
        return _delete(op.path, ocs: op.ocs);
      default:
        return _get(op.path, ocs: op.ocs);
    }
  }

  DeckException _mapError(DioException e) {
    final status = e.response?.statusCode;
    // 尽量把服务器给的说明带出来（Deck 的 400 会写清哪个字段不合法），
    // 比拼一个「请求失败」有用得多。
    String? serverDetail;
    final data = e.response?.data;
    if (data is Map) {
      final message = data['message'] ?? data['error'];
      if (message is String && message.trim().isNotEmpty) {
        serverDetail = message.trim();
      }
    } else if (data is String && data.trim().isNotEmpty && data.length < 300) {
      serverDetail = data.trim();
    }

    switch (status) {
      case 400:
        return DeckException(
          serverDetail == null
              ? DeckStrings.current.errorBadRequest
              : DeckStrings.current.errorServerDetail(serverDetail),
          statusCode: 400,
        );
      case 401:
        onUnauthorized?.call();
        return DeckAuthException(DeckStrings.current.errorUnauthorized);
      case 403:
        return DeckException(
          serverDetail == null
              ? DeckStrings.current.errorForbidden
              : DeckStrings.current.errorServerDetail(serverDetail),
          statusCode: 403,
        );
      case 404:
        return DeckException(DeckStrings.current.errorNotFound,
            statusCode: 404);
      case 409:
        return DeckConflictException(DeckStrings.current.errorConflict);
      case 412:
        return DeckConflictException(DeckStrings.current.errorConflict);
    }

    // 5xx 是服务器/网关自己出问题（502 Bad Gateway 最常见），
    // 把裸状态文案「Bad Gateway」丢给用户没意义，换成能读懂的一句。
    if (status != null && status >= 500) {
      return DeckException(DeckStrings.current.errorServerUnavailable(status),
          statusCode: status);
    }

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return DeckException('${DeckStrings.current.errorTimeout}: $baseUrl');
      case DioExceptionType.connectionError:
        return DeckException(DeckStrings.current.errorNetwork(baseUrl));
      case DioExceptionType.badCertificate:
        return DeckException(DeckStrings.current.errorCert);
      default:
        final detail = e.response?.statusMessage ?? e.message ?? 'unknown';
        return DeckException(DeckStrings.current.errorRequestFailed(detail),
            statusCode: status);
    }
  }

  static Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is List && value.length == 1 && value.first is Map) {
      return Map<String, dynamic>.from(value.first as Map);
    }
    throw DeckException(DeckStrings.current.errorBadPayload);
  }

  static List<dynamic> _asList(dynamic value) {
    if (value is List) return value;
    if (value is Map) {
      final ocs = value['ocs'];
      if (ocs is Map && ocs['data'] is List) return ocs['data'] as List;
      if (value['data'] is List) return value['data'] as List;
    }
    throw DeckException(DeckStrings.current.errorBadPayload);
  }
}

/// 只记「方法 + 路径 + 状态码 + 耗时」的网络日志拦截器。
///
/// 不碰 header（Authorization 就在这里）、不碰请求体（卡片正文、评论原文）、
/// 不碰 query（有些接口把参数塞在 URL 上）：要排障看这四样就够定位，
/// 真要看内容用户自己开会话级调试，不该由日志替他记下来。
/// 瞬时故障重试。
///
/// 之前只有实时推送和离线队列有重试，普通 GET 一次 502 或连接被掐就让整块
/// 看板报错、要用户手动点一次重试。这里补上：**只重试幂等请求**（GET/HEAD），
/// 写操作绝不重放——同一条创建请求重放两次就是两张卡。
class _RetryInterceptor extends Interceptor {
  _RetryInterceptor(this._dio);

  final Dio _dio;

  /// 额外重试次数（总共最多 [attempts] + 1 次）。
  static const int attempts = 2;

  static const String _countKey = 'retryCount';

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final method = options.method.toUpperCase();
    final idempotent = method == 'GET' || method == 'HEAD';
    final tried = (options.extra[_countKey] as int?) ?? 0;
    if (!idempotent || tried >= attempts || !_transient(err)) {
      return handler.next(err);
    }
    // 300ms、900ms：第一次重试快点，第二次让服务端缓过来。
    await Future<void>.delayed(Duration(milliseconds: 300 * (1 << tried)));
    options.extra = {...options.extra, _countKey: tried + 1};
    try {
      final response = await _dio.fetch<dynamic>(options);
      return handler.resolve(response);
    } on DioException catch (e) {
      return handler.next(e);
    }
  }

  /// 值得再试一次的失败：连接层抖动，或服务端明确说「稍后再来」。
  static bool _transient(DioException err) {
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return true;
      case DioExceptionType.badResponse:
        final status = err.response?.statusCode ?? 0;
        return status == 429 || status == 502 || status == 503 || status == 504;
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
      case DioExceptionType.transformTimeout:
        return false;
    }
  }
}

class _HttpLogInterceptor extends Interceptor {
  const _HttpLogInterceptor();

  static const String _startedAt = '_deckLogStartedAt';

  int _elapsedMs(RequestOptions options) {
    final started = options.extra[_startedAt];
    if (started is! int) return 0;
    return (DateTime.now().microsecondsSinceEpoch - started) ~/ 1000;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startedAt] = DateTime.now().microsecondsSinceEpoch;
    handler.next(options);
  }

  @override
  void onResponse(
      Response<dynamic> response, ResponseInterceptorHandler handler) {
    final o = response.requestOptions;
    DeckLog.instance.info(
      'http',
      '${o.method} ${o.uri.path} → ${response.statusCode ?? 0}  ${_elapsedMs(o)}ms',
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final o = err.requestOptions;
    final status = err.response?.statusCode;
    // 5xx 和「完全没连上」算错误，4xx 多是权限/冲突一类的正常业务回应，记警告。
    final level = status == null || status >= 500
        ? DeckLogLevel.error
        : DeckLogLevel.warn;
    DeckLog.instance.add(
      level,
      'http',
      '${o.method} ${o.uri.path} → ${status ?? err.type.name}  '
      '${_elapsedMs(o)}ms  ${err.message ?? ''}',
    );
    handler.next(err);
  }
}

/// 对外的客户端类型：底层（连接、认证、错误映射、重试、日志）在
/// [DeckClientBase]，各业务域的接口按域拆在 `core/api/*.dart` 里，
/// 以 mixin 的形式混进来。
///
/// 为什么是 mixin 而不是 extension：extension 的方法在静态解析时绑定，
/// 子类写同名方法**不会**覆盖它——测试里 `class _Fake extends DeckClient`
/// 覆写 `fetchBoards` 会静默失效、照旧打真网络。混入的成员是真正的实例
/// 方法，可以被覆写、可以被 mock，这是可测性的底线。
class DeckClient extends DeckClientBase
    with
        DeckAclApi,
        DeckActivityAttachmentsApi,
        DeckAttachmentsApi,
        DeckBoardConfigApi,
        DeckBoardsApi,
        DeckCardsApi,
        DeckCommentsApi,
        DeckImportApi,
        DeckLabelsApi,
        DeckNotificationsApi,
        DeckParticipantsApi,
        DeckSessionApi,
        DeckStacksApi {
  DeckClient({
    required super.baseUrl,
    required super.username,
    required super.appPassword,
    super.dio,
    super.timeout,
    super.etags,
  });
}
