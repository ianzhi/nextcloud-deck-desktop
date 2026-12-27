// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckImportApi on DeckClientBase {
  // ------------------------------------------------------------ 导入（Trello）

  /// 支持从哪些系统导入。服务端没有这个功能时返回空列表（404/405 也当没有）。
  ///
  /// 这是 v1.2 才有的新接口，老服务器上会 404；这里吞掉错误返回空，
  /// 界面据此决定要不要显示导入入口。
  Future<List<String>> fetchImportSystems() async {
    try {
      final data = await _get('/boards/import/getSystems');
      return DeckClientBase._asList(data).map((e) => '${e ?? ''}'.trim()).where((e) => e.isNotEmpty).toList();
    } on DeckException {
      // DeckOfflineException 是 DeckException 的子类，断网也走这一条。
      return const [];
    }
  }

  /// 某个导入系统的配置 schema（`GET /boards/import/config/system/{schema}`）。
  Future<Map<String, dynamic>> fetchImportConfig(String system) async {
    final data = await _get('/boards/import/config/system/$system');
    return DeckClientBase._asMap(data);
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

  /// 看板成员列表：卡片的负责人只能是这块板上的人。
  ///
  /// 走 `/users`（Deck 的 BoardApiController::getUsers），这是官方文档里的
  /// 路由；`/participants` 那版只在个别分支存在。服务器明确说没有（404/405）
  /// 就记下来，本次会话不再问，负责人候选按空处理。
}
