// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckCommentsApi on DeckClientBase {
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
    return DeckClientBase._asList(data)
        .map((e) => DeckComment.fromJson(DeckClientBase._asMap(e), cardId: cardId))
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
    return DeckComment.fromJson(DeckClientBase._asMap(data), cardId: cardId);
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
    return DeckComment.fromJson(DeckClientBase._asMap(data), cardId: cardId);
  }

  Future<void> deleteComment(int cardId, int commentId) async {
    await _delete('/cards/$cardId/comments/$commentId', ocs: true);
  }
}
