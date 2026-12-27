// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckBoardConfigApi on DeckClientBase {
  // ---------------------------------------------------------- 板级设置（config）

  /// 读一块板的设置。返回服务端原始的那几个键，交给
  /// [DeckBoardSettings.fromJson] 容错解析。
  Future<Map<String, dynamic>> fetchBoardConfig(int boardId) async {
    final data = _unwrapOcs(await _get('/config/$boardId', ocs: true));
    return DeckClientBase._asMap(data);
  }

  /// 改一项设置。Deck 的 config 路由把 key 直接拼在路径里，
  /// 形如 `POST /config/{boardId}/notify-due`，body `{"value": ...}`。
  ///
  /// 上游文档里还写过 `board:{boardId}:{key}` 那种带前缀的 key，实际服务端
  /// 只认前者（前缀是它内部给不同板隔离用的，不再从请求里读），所以这里不加前缀。
  Future<void> setBoardConfig(int boardId, String key, Object? value) async {
    await _post('/config/$boardId/$key', body: {'value': value}, ocs: true);
  }
}
