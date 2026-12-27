// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckStacksApi on DeckClientBase {
  // ---------------------------------------------------------------- 列

  Future<DeckStack> createStack({
    required int boardId,
    required String title,
    int order = 999,
  }) async {
    final data = await _post('/boards/$boardId/stacks',
        body: {'title': title, 'order': order});
    return DeckStack.fromJson(DeckClientBase._asMap(data), boardId: boardId);
  }

  /// 已归档的列：服务端单独一个路由，板详情的 `stacks` 里不带它们。
  Future<List<DeckStack>> fetchArchivedStacks(int boardId) async {
    final data = await _get('/boards/$boardId/stacks/archived');
    return DeckClientBase._asList(data)
        .map((e) => DeckStack.fromJson(DeckClientBase._asMap(e), boardId: boardId))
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
    return DeckStack.fromJson(DeckClientBase._asMap(data), boardId: boardId);
  }

  Future<void> deleteStack({required int boardId, required int stackId}) async {
    await _delete('/boards/$boardId/stacks/$stackId');
  }

  /// 把一列里所有卡片归档（Deck 的「归档这一列」）。
  Future<void> archiveStack(
      {required int boardId, required int stackId}) async {
    await _post('/boards/$boardId/stacks/$stackId/archive');
  }
}
