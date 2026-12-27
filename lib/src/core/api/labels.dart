// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckLabelsApi on DeckClientBase {
  // -------------------------------------------------------------- 标签

  /// Deck 的标签颜色是 6 位十六进制、不带 `#`；服务端对长度和字符很挑，
  /// 所以这里统一清洗一遍，别让 UI 传进来 `# FF7A66` 这种。

  Future<DeckLabel> createLabel({
    required int boardId,
    required String title,
    required String color,
  }) async {
    final data = await _post('/boards/$boardId/labels', body: {
      'title': title.trim(),
      'color': DeckClientBase._cleanLabelColor(color),
    });
    return DeckLabel.fromJson(DeckClientBase._asMap(data));
  }

  Future<DeckLabel> updateLabel({
    required int boardId,
    required int labelId,
    required String title,
    required String color,
  }) async {
    final data = await _put('/boards/$boardId/labels/$labelId', body: {
      'title': title.trim(),
      'color': DeckClientBase._cleanLabelColor(color),
    });
    return DeckLabel.fromJson(DeckClientBase._asMap(data));
  }

  Future<void> deleteLabel({
    required int boardId,
    required int labelId,
  }) async {
    await _delete('/boards/$boardId/labels/$labelId');
  }
}
