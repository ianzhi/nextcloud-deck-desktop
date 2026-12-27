// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckParticipantsApi on DeckClientBase {
  Future<List<DeckBoardParticipant>> fetchParticipants(int boardId) async {
    if (_boardUsersSupported == false) return const [];
    try {
      final data = await _get('/boards/$boardId/users');
      _boardUsersSupported = true;
      return DeckClientBase._asList(data)
          .map((e) => DeckBoardParticipant.fromJson(DeckClientBase._asMap(e)))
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
}
