// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckSessionApi on DeckClientBase {
  // -------------------------------------------------- 会话（谁在这块板上）

  /// 登记「我正在看这块板」，返回服务端给的会话 token。
  ///
  /// 这三个接口在 OCS 组（`/ocs/v2.php/apps/deck/api/v1.0/session/...`），
  /// 不在普通 API 下；token 过期时 sync 会 404，调用方要重新 create。
  Future<String?> createBoardSession(int boardId) async {
    final data = _unwrapOcs(
      await _put('/session/create', body: {'boardId': boardId}, ocs: true),
    );
    final map = DeckClientBase._asMap(data);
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
}
