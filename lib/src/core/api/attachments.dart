// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckAttachmentsApi on DeckClientBase {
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
      final map = DeckClientBase._asMap(
        data is Map && data['attachment'] is Map ? data['attachment'] : data,
      );
      return DeckAttachment.fromJson(map);
    } on DioException catch (e) {
      if (DeckClientBase._isOffline(e)) {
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
      if (DeckClientBase._isOffline(e)) {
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
    final list = DeckClientBase._asList(data)
        .map((e) => DeckActivity.fromJson(DeckClientBase._asMap(e)))
        .toList()
      ..sort((a, b) =>
          (b.datetime ?? DateTime(0)).compareTo(a.datetime ?? DateTime(0)));
    return list;
  }
}
