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
class DeckClient {
  DeckClient({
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

  /// 用户头像地址。私有实例要求带认证头，请用 [basicAuthHeader]。
  String avatarUrl({int size = 64}) =>
      '$baseUrl/index.php/avatar/${Uri.encodeComponent(username)}/$size';

  static String basicAuthHeader(String username, String appPassword) =>
      'Basic ${base64Encode(utf8.encode('$username:$appPassword'))}';

  /// OCS 里的用户信息：只用来取显示名（账号切换菜单里显示），失败返回 null，
  /// 不影响任何业务数据。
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

  // ---------------------------------------------------------------- 看板

  /// 看板清单。
  ///
  /// [details] 为真时带上 `?details=true`，服务端一次把 labels / stacks /
  /// users / acl 一起塞回来（首屏刷新用，省掉每块板各拉一次的往返）。
  /// 默认仍是轻量版：只拉标题和权限，进入某块板时再取详情。
  Future<List<DeckBoard>> fetchBoards({bool details = false}) async {
    // 清单带 ETag：没变就是 304，直接把缓存那份交还给上层（[DeckNotModified]）。
    final res = await _conditionalGet(
      '/boards',
      key: details ? 'boards.details' : 'boards',
      query: details ? const {'details': 'true'} : null,
    );
    if (res == null) throw const DeckNotModified();
    final data = res.data;
    final boards = _asList(data)
        .map(_asMap)
        // Deck 删看板是软删除，`/boards` 仍然把回收站里的看板吐出来，
        // 只是 `deletedAt` 有值；不过滤的话删完一刷新又回来了。
        .where((m) {
          final deleted = m['deletedAt'];
          return deleted == null || deleted == 0 || deleted == '0';
        })
        .map((m) => DeckBoard.fromJson(m, withStacks: details))
        .toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return boards;
  }

  /// 回收站里的看板。
  ///
  /// 和 [fetchBoards] 同一个接口的另一半：`DELETE /boards/{id}` 只是打上
  /// `deletedAt`，这些记录仍然会随 `/boards` 一起返回，只是被上面过滤掉了。
  Future<List<DeckBoard>> fetchDeletedBoards() async {
    final data = await _get('/boards');
    final boards = _asList(data)
        .map(_asMap)
        .where((m) {
          final deleted = m['deletedAt'];
          return deleted != null && deleted != 0 && deleted != '0';
        })
        .map((m) => DeckBoard.fromJson(m, withStacks: false))
        .toList()
      // 最近删的排前面，方便找回刚手滑删掉的那块。
      ..sort((a, b) => (b.deletedAt ?? DateTime(0))
          .compareTo(a.deletedAt ?? DateTime(0)));
    return boards;
  }

  /// 撤销删除（服务端 `board_api#undo_delete`）。
  Future<void> restoreBoard(int boardId) async {
    await _post('/boards/$boardId/undo_delete');
  }

  /// 看板详情。
  ///
  /// 注意：Deck 的 `GET /boards/{id}` **只返回看板元数据**（title / color /
  /// labels / permissions），列和卡片是另一个接口 `GET /boards/{id}/stacks`。
  /// 只调前者会得到一块没有任何列的空看板，所以这里必须两个都拉再合并。
  /// [cached] 是本地缓存里这块板的上一次快照。
  ///
  /// 传进来能省一个来回：某个接口 304 说明「和上次一样」，那上次的正文就是
  /// 缓存里这一份，不用再补拉一次。缓存是每次拉完立刻写的，和 ETag 同步。
  Future<DeckBoard> fetchBoard(int boardId, {DeckBoard? cached}) async {
    // 两个接口各带各的 ETag。都 304 才是「这块板真没变」，抛
    // [DeckNotModified] 让上层继续用缓存；只中一个就补拉另一个
    // （子元素变了父级 ETag 也会变，但反过来不成立）。
    final metaKey = 'board.$boardId';
    final stacksKey = 'stacks.$boardId';
    // 两个请求互不依赖，**并发发**：串行时一次看板要等两个来回，实测这两笔
    // 各占一半时间（fetch 617ms 里有 300ms 是纯等待）。并发只花一个来回。
    final both = await Future.wait([
      _conditionalGet('/boards/$boardId', key: metaKey),
      _conditionalGet('/boards/$boardId/stacks', key: stacksKey),
    ]);
    final meta = both[0];
    final stacksRes = both[1];
    if (meta == null && stacksRes == null) throw const DeckNotModified();
    // 只中一边就补另一边：父子 ETag 会一起变，反过来不一定，不能直接复用。
    // 但要补的正文其实就在缓存里（304 等于「和缓存那份一样」），不用再跑一趟；
    // 只有没有缓存时才真发请求。两边都要补时同样并发，还是只花一个来回。
    final refilled = await Future.wait([
      if (meta != null)
        Future.value(meta.data)
      else if (cached != null)
        Future.value(cached.toJson())
      else
        _get('/boards/$boardId'),
      if (stacksRes != null)
        Future.value(stacksRes.data)
      else if (cached != null)
        Future.value([for (final stack in cached.stacks) stack.toJson()])
      else
        _get('/boards/$boardId/stacks'),
    ]);
    final metaData = refilled[0];
    final stacksData = refilled[1];
    final board = DeckBoard.fromJson(_asMap(metaData), withStacks: false);

    final stacks = <DeckStack>[
      ...board.stacks,
      for (final item in _asList(stacksData))
        if (item is Map)
          DeckStack.fromJson(Map<String, dynamic>.from(item), boardId: boardId),
    ];
    // 极少数版本详情里也带 stacks，按 id 去重。
    final byId = <int, DeckStack>{};
    for (final stack in stacks) {
      byId.putIfAbsent(stack.id, () => stack);
    }

    return DeckBoard(
      id: board.id,
      title: board.title,
      color: board.color,
      archived: board.archived,
      labels: board.labels,
      stacks: byId.values.toList(),
      // 权限、ACL、成员、设置只在元数据接口里，合并 stacks 时别丢掉，
      // 否则上层永远看不到 PERMISSION_MANAGE。
      ownerUid: board.ownerUid,
      permissions: board.permissions,
      acl: board.acl,
      members: board.members,
      settings: board.settings,
    );
  }

  Future<DeckBoard> createBoard(String title, {String color = '0082C9'}) async {
    final data = await _post('/boards', body: {'title': title, 'color': color});
    return DeckBoard.fromJson(_asMap(data), withStacks: false);
  }

  Future<DeckBoard> updateBoard({
    required int boardId,
    required String title,
    required String color,
    bool archived = false,
  }) async {
    final data = await _put('/boards/$boardId',
        body: {'title': title, 'color': color, 'archived': archived});
    return DeckBoard.fromJson(_asMap(data), withStacks: false);
  }

  Future<void> deleteBoard(int boardId) async {
    await _delete('/boards/$boardId');
  }

  // ---------------------------------------------------------- 板级设置（config）

  /// 读一块板的设置。返回服务端原始的那几个键，交给
  /// [DeckBoardSettings.fromJson] 容错解析。
  Future<Map<String, dynamic>> fetchBoardConfig(int boardId) async {
    final data = _unwrapOcs(await _get('/config/$boardId', ocs: true));
    return _asMap(data);
  }

  /// 改一项设置。Deck 的 config 路由把 key 直接拼在路径里，
  /// 形如 `POST /config/{boardId}/notify-due`，body `{"value": ...}`。
  ///
  /// 上游文档里还写过 `board:{boardId}:{key}` 那种带前缀的 key，实际服务端
  /// 只认前者（前缀是它内部给不同板隔离用的，不再从请求里读），所以这里不加前缀。
  Future<void> setBoardConfig(int boardId, String key, Object? value) async {
    await _post('/config/$boardId/$key', body: {'value': value}, ocs: true);
  }

  // -------------------------------------------------------------- 成员与权限

  /// 分享候选：Deck 的 ACL 与文件分享共用身份体系，所以先走 sharees 检索。
  ///
  /// `itemType=file&shareType=0` 是 Deck 自己的用法（它借用文件分享的搜索），
  /// 返回 users / groups / circles 三段候选。
  Future<List<DeckSharee>> searchSharees(String term) async {
    // 这个路由不在 deck 应用下，_url 的前缀拼不上，所以自己带完整地址。
    final res = await _guard(
      () => _dio.get<dynamic>(
        '$baseUrl/ocs/v2.php/apps/files_sharing/api/v1/sharees',
        queryParameters: {
          'format': 'json',
          'itemType': 'file',
          'shareType': 0,
          'search': term,
        },
      ),
      path: '/sharees',
      ocs: true,
    );
    final map = _asMap(_unwrapOcs(res.data));
    List<DeckSharee> pick(String key, DeckAclType type) => _asList(map[key])
        .whereType<Map>()
        .map((e) =>
            DeckSharee.fromJson(Map<String, dynamic>.from(e), type))
        .where((s) => s.value.isNotEmpty)
        .toList();
    return [
      ...pick('users', DeckAclType.user),
      ...pick('groups', DeckAclType.group),
      ...pick('circles', DeckAclType.circle),
    ];
  }

  /// 增删改 ACL 的响应都是「这块板的完整 ACL 数组」，直接整体替换本地那份。
  List<DeckAcl> _parseAcl(dynamic data) => _asList(_unwrapOcs(data))
      .whereType<Map>()
      .map((e) => DeckAcl.fromJson(Map<String, dynamic>.from(e)))
      .where((a) => a.participantUid.isNotEmpty)
      .toList();

  Future<List<DeckAcl>> addBoardAcl({
    required int boardId,
    required DeckAclType type,
    required String participant,
    bool permissionEdit = true,
    bool permissionShare = false,
    bool permissionManage = false,
  }) async =>
      _parseAcl(await _post('/boards/$boardId/acl', body: {
        'type': type.code,
        'participant': participant,
        'permissionEdit': permissionEdit,
        'permissionShare': permissionShare,
        'permissionManage': permissionManage,
      }));

  Future<List<DeckAcl>> updateBoardAcl({
    required int boardId,
    required int aclId,
    required bool permissionEdit,
    bool permissionShare = false,
    bool permissionManage = false,
  }) async =>
      _parseAcl(await _put('/boards/$boardId/acl/$aclId', body: {
        'permissionEdit': permissionEdit,
        'permissionShare': permissionShare,
        'permissionManage': permissionManage,
      }));

  Future<List<DeckAcl>> deleteBoardAcl({
    required int boardId,
    required int aclId,
  }) async {
    // 删除也要读响应（服务端回的是剩余 ACL 数组），走 _delete 拿不到 body。
    final res = await _guard(
      () => _dio.delete<dynamic>(_url('/boards/$boardId/acl/$aclId')),
      path: '/boards/$boardId/acl/$aclId',
      method: 'DELETE',
    );
    return _parseAcl(res.data);
  }

  // -------------------------------------------------------------- 标签

  /// Deck 的标签颜色是 6 位十六进制、不带 `#`；服务端对长度和字符很挑，
  /// 所以这里统一清洗一遍，别让 UI 传进来 `# FF7A66` 这种。
  static String _cleanLabelColor(String color) {
    final hex = color.replaceAll('#', '').trim().toUpperCase();
    if (hex.length == 8) return hex.substring(2);
    if (hex.length == 3) {
      return hex.split('').map((c) => '$c$c').join();
    }
    return hex.padRight(6, '0').substring(0, 6);
  }

  Future<DeckLabel> createLabel({
    required int boardId,
    required String title,
    required String color,
  }) async {
    final data = await _post('/boards/$boardId/labels', body: {
      'title': title.trim(),
      'color': _cleanLabelColor(color),
    });
    return DeckLabel.fromJson(_asMap(data));
  }

  Future<DeckLabel> updateLabel({
    required int boardId,
    required int labelId,
    required String title,
    required String color,
  }) async {
    final data = await _put('/boards/$boardId/labels/$labelId', body: {
      'title': title.trim(),
      'color': _cleanLabelColor(color),
    });
    return DeckLabel.fromJson(_asMap(data));
  }

  Future<void> deleteLabel({
    required int boardId,
    required int labelId,
  }) async {
    await _delete('/boards/$boardId/labels/$labelId');
  }

  // ---------------------------------------------------------------- 列

  Future<DeckStack> createStack({
    required int boardId,
    required String title,
    int order = 999,
  }) async {
    final data = await _post('/boards/$boardId/stacks',
        body: {'title': title, 'order': order});
    return DeckStack.fromJson(_asMap(data), boardId: boardId);
  }

  /// 已归档的列：服务端单独一个路由，板详情的 `stacks` 里不带它们。
  Future<List<DeckStack>> fetchArchivedStacks(int boardId) async {
    final data = await _get('/boards/$boardId/stacks/archived');
    return _asList(data)
        .map((e) => DeckStack.fromJson(_asMap(e), boardId: boardId))
        .toList();
  }

  /// 调整列的顺序。走 Deck 的老路由（不带 api/v1.0），`order` 是 0 起的序号。
  Future<void> reorderStack({
    required int boardId,
    required int stackId,
    required int order,
  }) async {
    await _put('/stacks/$stackId/reorder',
        body: {'order': order}, legacy: true);
  }

  Future<DeckStack> updateStack({
    required int boardId,
    required DeckStack stack,
    String? title,
    int? order,
    bool? archived,
  }) async {
    final data = await _put('/boards/$boardId/stacks/${stack.id}', body: {
      'title': title ?? stack.title,
      'order': order ?? stack.order,
      'archived': archived ?? stack.archived,
    });
    return DeckStack.fromJson(_asMap(data), boardId: boardId);
  }

  Future<void> deleteStack({required int boardId, required int stackId}) async {
    await _delete('/boards/$boardId/stacks/$stackId');
  }

  /// 把一列里所有卡片归档（Deck 的「归档这一列」）。
  Future<void> archiveStack(
      {required int boardId, required int stackId}) async {
    await _post('/boards/$boardId/stacks/$stackId/archive');
  }

  // ---------------------------------------------------------------- 卡片

  Future<DeckCard> createCard({
    required int boardId,
    required int stackId,
    required String title,
    String description = '',
    DateTime? dueDate,
    int order = 999,
  }) async {
    // Deck 要求 title / type / order 三个必填；description 空串没问题，
    // duedate 不传（传 null 也行，部分版本对 null 处理不一致）。
    final data = await _post(
      '/boards/$boardId/stacks/$stackId/cards',
      body: {
        'title': title,
        'type': 'plain',
        'order': order,
        if (description.isNotEmpty) 'description': description,
        if (dueDate != null) 'duedate': dueDate.toUtc().toIso8601String(),
      },
    );
    return DeckCard.fromJson(_asMap(data), fallbackStackId: stackId);
  }

  /// 只发变化字段，其余用卡片现状补齐（Deck 的 PUT 是全量覆盖）。
  Future<DeckCard> updateCard(
    DeckCard card, {
    required int boardId,
    String? title,
    String? description,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? done,
    bool clearDone = false,
    bool? archived,
    int? order,
    List<DeckLabel>? labels,
    String? color,
    bool clearColor = false,
  }) async {
    final target = card.copyWith(
      title: title,
      description: description,
      dueDate: dueDate,
      clearDueDate: clearDueDate,
      done: done,
      clearDone: clearDone,
      archived: archived,
      order: order,
      labels: labels,
      color: color,
      clearColor: clearColor,
    );
    final data = await _put(
      '/boards/$boardId/stacks/${card.stackId}/cards/${card.id}',
      body: target.toWriteBody(ownerFallback: username),
    );
    // Deck 的 PUT 不认 `labels`，标签要单独增删。
    if (labels != null) {
      final before = card.labels.map((l) => l.id).toSet();
      final after = labels.map((l) => l.id).toSet();
      for (final id in after.difference(before)) {
        await _put(
          '/boards/$boardId/stacks/${card.stackId}/cards/${card.id}/assignLabel',
          body: {'labelId': id},
        );
      }
      for (final id in before.difference(after)) {
        await _put(
          '/boards/$boardId/stacks/${card.stackId}/cards/${card.id}/removeLabel',
          body: {'labelId': id},
        );
      }
    }
    return DeckCard.fromJson(_asMap(data), fallbackStackId: card.stackId);
  }

  /// 换列 / 改顺序。目标列必须放在路径里：Deck 的路由带 `{stackId}`，
  /// 框架会用 URL 参数覆盖 body 里的同名值，body 里写 stackId 是不生效的。
  /// `order` 是列内 0 起的序号。
  Future<DeckCard> moveCard(
    DeckCard card, {
    required int boardId,
    required int toStackId,
    required int order,
  }) async {
    await _put(
      '/boards/$boardId/stacks/$toStackId/cards/${card.id}/reorder',
      body: {'order': order, 'stackId': toStackId},
    );
    return card.copyWith(stackId: toStackId, order: order);
  }

  Future<void> deleteCard(DeckCard card, {required int boardId}) async {
    await _delete('/boards/$boardId/stacks/${card.stackId}/cards/${card.id}');
  }

  // ---------------------------------------------------------------- 评论
  //
  // 注意前缀：评论走 OCS 组，`{baseUrl}/ocs/v2.php/apps/deck/api/v1.0/cards/{id}/comments`。
  // 写成 `/index.php/apps/deck/api/v1.0/boards/{b}/stacks/{s}/cards/{c}/comments`
  // 会得到 405。

  /// 评论列表，按 50 条一页翻（[offset] 是从 0 开始的条数偏移）。
  ///
  /// 服务端按 `id` 倒序给（最新在前），翻页时不要把结果再排序，否则第 2 页
  /// 会插到第 1 页前面，看着像重复。
  Future<List<DeckComment>> fetchComments(
    int cardId, {
    int limit = deckCommentPageSize,
    int offset = 0,
  }) async {
    final data = _unwrapOcs(await _get('/cards/$cardId/comments',
        ocs: true, query: {'limit': limit, 'offset': offset}));
    return _asList(data)
        .map((e) => DeckComment.fromJson(_asMap(e), cardId: cardId))
        .toList();
  }

  /// 改评论正文。服务端只允许作者改，别人调会 403（已映射成可读文案）。
  Future<DeckComment> updateComment(
    int cardId,
    int commentId,
    String message,
  ) async {
    final data = _unwrapOcs(await _put(
      '/cards/$cardId/comments/$commentId',
      body: {'message': message},
      ocs: true,
    ));
    return DeckComment.fromJson(_asMap(data), cardId: cardId);
  }

  Future<DeckComment> createComment(
    int cardId,
    String message, {
    int parentId = 0,
  }) async {
    final body = <String, dynamic>{'message': message};
    if (parentId != 0) body['parentId'] = parentId;
    final data = _unwrapOcs(
        await _post('/cards/$cardId/comments', body: body, ocs: true));
    return DeckComment.fromJson(_asMap(data), cardId: cardId);
  }

  Future<void> deleteComment(int cardId, int commentId) async {
    await _delete('/cards/$cardId/comments/$commentId', ocs: true);
  }

  // ---------------------------------------------------------------- 活动

  /// 卡片附件列表。
  ///
  /// 必须走 **v1.1**：v1.0 的 `AttachmentApiController::getAll` 里有一句
  /// `array_filter(..., type === 'deck_file')`，从网盘分享挂上来的 `file`
  /// 附件会被全部过滤掉，看着就像没挂上。v1.1 只多了路由里的 board/stack 段，
  /// 服务端不校验它们与卡片的关系，但带上真实值总归更稳妥。
  Future<List<DeckAttachment>> fetchAttachments(
    int cardId, {
    int boardId = 0,
    int stackId = 0,
  }) async {
    final data = _unwrapOcs(
      await _get(
        '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments',
        v11: true,
      ),
    );
    // 软删除的附件还在列表里（`deletedAt` 有值），要不要显示交给界面决定：
    // 这里全量返回，调用方自己按 [DeckAttachment.isDeleted] 过滤。
    return _asList(data)
        .map((e) => DeckAttachment.fromJson(_asMap(e)))
        .toList();
  }

  /// 恢复一个被软删的附件。
  ///
  /// 上游文档把 restore 写在 v1.0 组（路径不带 `{type}`），v1.1 也照着同形状
  /// 收了一份。这里先试 v1.1（新服务端走这条），404/405 再回落 v1.0。
  Future<void> restoreAttachment({
    required int boardId,
    required int stackId,
    required int cardId,
    required int attachmentId,
    String type = 'deck_file',
  }) async {
    final base = '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments';
    try {
      await _put('$base/$type/$attachmentId/restore', v11: true, body: null);
    } on DeckException catch (e) {
      if (e.statusCode != 404 && e.statusCode != 405) rethrow;
      await _put('$base/$attachmentId/restore', body: null);
    }
  }

  /// 删附件。v1.1 的路径里带 `{type}`（`deck_file` / `file`），
  /// 删分享挂载的附件这一步其实就是「取消分享」，网盘原件不动。
  Future<void> deleteAttachment({
    required int boardId,
    required int stackId,
    required int cardId,
    required int attachmentId,
    String type = 'deck_file',
  }) {
    return _delete(
      '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments/'
      '$type/$attachmentId',
      v11: true,
    );
  }

  /// 取附件内容（预览 / 下载用）。
  ///
  /// 只能走 **v1.1** 的 `display`：它对 `file` 类型（网盘分享挂上来的）也能
  /// 直接吐字节；老的 `/cards/{id}/attachment/{id}` 对这类附件是 403。
  /// 系统浏览器没有应用密码，所以这里必须自己带认证把字节拉回来。
  Future<Uint8List> downloadAttachment({
    required int boardId,
    required int stackId,
    required int cardId,
    required int attachmentId,
    String type = 'deck_file',
  }) async {
    try {
      final res = await _dio.get<List<int>>(
        _url(
          '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments/'
          '$type/$attachmentId',
          v11: true,
        ),
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(res.data ?? const <int>[]);
    } on DioException catch (e) {
      if (_isOffline(e)) {
        throw DeckException(DeckStrings.current.errorNeedsNetwork);
      }
      throw _mapError(e);
    }
  }

  /// 附件原地更新（只支持 `deck_file` 类型，网盘分享挂上来的改不了）。
  ///
  /// 走 **v1.1** 的 `PUT .../attachments/{id}`，body 传 `title` / `data`。
  /// 用来给「随手传的文件」补个说明，比删了重传省事。
  Future<DeckAttachment> updateAttachment({
    required int boardId,
    required int stackId,
    required int cardId,
    required int attachmentId,
    String? title,
    String? data,
  }) async {
    final res = await _put(
      '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments/'
      '$attachmentId',
      body: {
        if (title != null) 'title': title,
        if (data != null) 'data': data,
      },
      v11: true,
    );
    final payload = _unwrapOcs(res);
    final map = _asMap(
      payload is Map && payload['attachment'] is Map
          ? payload['attachment']
          : payload,
    );
    return DeckAttachment.fromJson(map);
  }

  // -------------------------------------------------- 会话（谁在这块板上）

  /// 登记「我正在看这块板」，返回服务端给的会话 token。
  ///
  /// 这三个接口在 OCS 组（`/ocs/v2.php/apps/deck/api/v1.0/session/...`），
  /// 不在普通 API 下；token 过期时 sync 会 404，调用方要重新 create。
  Future<String?> createBoardSession(int boardId) async {
    final data = _unwrapOcs(
      await _put('/session/create', body: {'boardId': boardId}, ocs: true),
    );
    final map = _asMap(data);
    final token = map['token'];
    return token is String && token.isNotEmpty ? token : null;
  }

  /// 续期：告诉服务端这个会话还开着。
  Future<void> syncBoardSession({
    required int boardId,
    required String token,
  }) async {
    await _post('/session/sync',
        body: {'boardId': boardId, 'token': token}, ocs: true);
  }

  /// 关掉会话（离开看板时调）。
  Future<void> closeBoardSession({
    required int boardId,
    required String token,
  }) async {
    await _post('/session/close',
        body: {'boardId': boardId, 'token': token}, ocs: true);
  }

  // ------------------------------------------------------------ 导入（Trello）

  /// 支持从哪些系统导入。服务端没有这个功能时返回空列表（404/405 也当没有）。
  ///
  /// 这是 v1.2 才有的新接口，老服务器上会 404；这里吞掉错误返回空，
  /// 界面据此决定要不要显示导入入口。
  Future<List<String>> fetchImportSystems() async {
    try {
      final data = await _get('/boards/import/getSystems');
      return _asList(data).map((e) => '${e ?? ''}'.trim()).where((e) => e.isNotEmpty).toList();
    } on DeckException {
      // DeckOfflineException 是 DeckException 的子类，断网也走这一条。
      return const [];
    }
  }

  /// 某个导入系统的配置 schema（`GET /boards/import/config/system/{schema}`）。
  Future<Map<String, dynamic>> fetchImportConfig(String system) async {
    final data = await _get('/boards/import/config/system/$system');
    return _asMap(data);
  }

  /// 发起导入：`system` + `config` + `data` 三件套。
  Future<void> importBoard({
    required String system,
    required Map<String, dynamic> config,
    required Object? data,
  }) async {
    await _post('/boards/import', body: {
      'system': system,
      'config': config,
      'data': data,
    });
  }

  /// 服务器有没有「看板成员」这个接口。null = 还没试过。
  ///
  /// 有的 Deck 部署根本没挂这个路由（现在这台就每次都回 405），如果不能
  /// 记住这一点，每开一次板就要白跑一次请求加一次握手。
  bool? _boardUsersSupported;

  /// 看板成员列表：卡片的负责人只能是这块板上的人。
  ///
  /// 走 `/users`（Deck 的 BoardApiController::getUsers），这是官方文档里的
  /// 路由；`/participants` 那版只在个别分支存在。服务器明确说没有（404/405）
  /// 就记下来，本次会话不再问，负责人候选按空处理。
  Future<List<DeckBoardParticipant>> fetchParticipants(int boardId) async {
    if (_boardUsersSupported == false) return const [];
    try {
      final data = await _get('/boards/$boardId/users');
      _boardUsersSupported = true;
      return _asList(data)
          .map((e) => DeckBoardParticipant.fromJson(_asMap(e)))
          .where((p) => p.uid.isNotEmpty)
          .toList();
    } on DeckException catch (e) {
      final status = e.statusCode ?? 0;
      if (status == 404 || status == 405) {
        _boardUsersSupported = false;
        DeckLog.instance.info(
          'http',
          '这台服务器没有看板成员接口（$status），负责人候选留空',
        );
        return const [];
      }
      rethrow;
    }
  }

  /// 指派 / 取消指派负责人。Deck 没有"设置负责人"的通用字段，
  /// 只有这两个独立动作（重复指派会 400）。
  Future<void> assignUser({
    required int boardId,
    required int stackId,
    required int cardId,
    required String userId,
  }) {
    return _put(
      '/boards/$boardId/stacks/$stackId/cards/$cardId/assignUser',
      body: {'userId': userId},
    );
  }

  Future<void> unassignUser({
    required int boardId,
    required int stackId,
    required int cardId,
    required String userId,
  }) {
    return _put(
      '/boards/$boardId/stacks/$stackId/cards/$cardId/unassignUser',
      body: {'userId': userId},
    );
  }

  /// 上传附件。
  ///
  /// 走 **v1.1** 的 `POST /boards/{b}/stacks/{s}/cards/{c}/attachments`：
  /// 老的 `/cards/{id}/attachments` 在 Deck 1.19 上已经没有 POST 路由
  /// （返回 405），v1.1 这条路能正常落到 `attachment_api_v11#create`。
  /// 服务器返回里有时是裸对象、有时包一层 `attachment`，两种都认。
  /// 附件不走离线队列：文件内容塞不进队列，断网时直接报错更清楚。
  Future<DeckAttachment> uploadAttachment({
    required int boardId,
    required int stackId,
    required int cardId,
    required String fileName,
    required List<int> bytes,
    String type = 'deck_file',
  }) async {
    final form = FormData.fromMap({
      'type': type,
      'file': MultipartFile.fromBytes(bytes, filename: fileName),
    });
    try {
      final res = await _dio.post<dynamic>(
        _url(
          '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments',
          v11: true,
        ),
        data: form,
      );
      final data = _unwrapOcs(res.data);
      final map = _asMap(
        data is Map && data['attachment'] is Map ? data['attachment'] : data,
      );
      return DeckAttachment.fromJson(map);
    } on DioException catch (e) {
      if (_isOffline(e)) {
        throw DeckException(DeckStrings.current.errorNeedsNetwork);
      }
      throw _mapError(e);
    }
  }

  /// 把网盘里已有的文件挂到卡片上。
  ///
  /// Deck 的「从文件添加」不是复制字节：官方网页端是建一个 share_type=12
  /// （TYPE_DECK）、share_with=卡片 id 的分享，附件列表就是按 share 查出来的。
  /// 所以这里走 files_sharing 的 OCS 接口，原件留在网盘原位、不占 Deck 空间。
  Future<void> shareFileWithCard({
    required int cardId,
    required String path,
  }) async {
    final normalized = path.startsWith('/') ? path : '/$path';
    try {
      final res = await _dio.post<dynamic>(
        '$baseUrl/ocs/v2.php/apps/files_sharing/api/v1/shares',
        queryParameters: {'format': 'json'},
        data: {
          'path': normalized,
          'shareType': 12,
          'shareWith': '$cardId',
        },
      );
      _checkShareResponse(res.data);
    } on DioException catch (e) {
      if (_isOffline(e)) {
        throw DeckException(DeckStrings.current.errorNeedsNetwork);
      }
      // 分享接口的报错在响应体里，比状态码有用得多（「不能分享给这个对象」等）。
      _checkShareResponse(e.response?.data);
      throw _mapError(e);
    }
  }

  /// OCS 分享响应：成功 statuscode 100（v1）或 200，别的都当失败。
  void _checkShareResponse(dynamic body) {
    if (body is! Map) return;
    final ocs = body['ocs'];
    if (ocs is! Map) return;
    final meta = ocs['meta'];
    if (meta is! Map) return;
    final code = meta['statuscode'];
    final ok = code == 100 || code == 200;
    if (ok) return;
    final message = meta['message'];
    throw DeckException(
      message is String && message.isNotEmpty
          ? message
          : DeckStrings.current.filesShareFailed,
      statusCode: code is int ? code : null,
    );
  }

  /// Deck 的活动流（只读）。`since` 传 0 表示取最近的。
  Future<List<DeckActivity>> fetchActivity({
    int since = 0,
    int limit = 50,
  }) async {
    final res = await _guard(
      () => _dio.get<dynamic>(
        _activityApi('/deck'),
        queryParameters: {'format': 'json', 'since': since, 'limit': limit},
      ),
      path: '/deck',
    );
    final data = _unwrapOcs(res.data);
    final list = _asList(data)
        .map((e) => DeckActivity.fromJson(_asMap(e)))
        .toList()
      ..sort((a, b) =>
          (b.datetime ?? DateTime(0)).compareTo(a.datetime ?? DateTime(0)));
    return list;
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
  Future<void> replay(PendingOp op) async {
    switch (op.method) {
      case 'POST':
        await _post(op.path, body: op.body, ocs: op.ocs);
      case 'PUT':
        await _put(op.path, body: op.body, ocs: op.ocs, legacy: op.legacy);
      case 'DELETE':
        await _delete(op.path, ocs: op.ocs);
      default:
        await _get(op.path, ocs: op.ocs);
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
        return DeckException(DeckStrings.current.errorUnauthorized,
            statusCode: 401);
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
