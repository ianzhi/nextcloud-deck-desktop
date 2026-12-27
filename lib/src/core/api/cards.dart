// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckCardsApi on DeckClientBase {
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
    return DeckCard.fromJson(DeckClientBase._asMap(data), fallbackStackId: stackId);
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
    return DeckCard.fromJson(DeckClientBase._asMap(data), fallbackStackId: card.stackId);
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
}
