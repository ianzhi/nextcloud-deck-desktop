// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_actions.dart';

mixin CardActions on ActionsBase {
  Future<bool> createCard(DeckStack stack, String title) async {
    final board = await _board(stack.boardId);
    if (board == null) return false;
    final order = stack.nextCardOrder;
    final localId = -DateTime.now().microsecondsSinceEpoch;
    final card = DeckCard(
      id: localId,
      stackId: stack.id,
      title: title,
      description: '',
      type: 'plain',
      order: order,
      lastModified: 0,
      archived: false,
    );
    return _apply(
      board: board,
      mutate: (b) => _replaceStack(
        b,
        stack.id,
        (s) => s.copyWith(cards: [...s.cards, card]),
      ),
      op: PendingOp(
        method: 'POST',
        path: '/boards/${board.id}/stacks/${stack.id}/cards',
        body: {'title': title, 'type': 'plain', 'order': order},
        createdAt: DateTime.now(),
        localId: localId,
      ),
    );
  }

  Future<bool> updateCard(
    DeckBoard board,
    DeckCard card, {
    String? title,
    String? description,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? done,
    bool clearDone = false,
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
      labels: labels,
      color: color,
      clearColor: clearColor,
    );
    DeckBoard mutate(DeckBoard b) => _replaceCard(
          b,
          card.stackId,
          card.id,
          (c) => c.copyWith(
            title: title,
            description: description,
            dueDate: dueDate,
            clearDueDate: clearDueDate,
            done: done,
            clearDone: clearDone,
            labels: labels,
            color: color,
            clearColor: clearColor,
          ),
        );

    if (card.id < 0) {
      return _rewriteQueued(
        board: board,
        localId: card.id,
        mutate: mutate,
        body: {
          'title': target.title,
          'type': target.type,
          'order': target.order,
          if (target.description.isNotEmpty) 'description': target.description,
          if (target.dueDate != null)
            'duedate': target.dueDate!.toUtc().toIso8601String(),
          if (target.done != null)
            'done': target.done!.toUtc().toIso8601String(),
          if (target.color != null) 'color': target.color,
        },
      );
    }

    final ok = await _apply(
      board: board,
      mutate: mutate,
      op: PendingOp(
        method: 'PUT',
        path: '/boards/${board.id}/stacks/${card.stackId}/cards/${card.id}',
        body: target.toWriteBody(ownerFallback: _ownerFallback),
        createdAt: DateTime.now(),
      ),
    );
    if (ok && labels != null) {
      await _syncLabels(board, card, labels);
    }
    if (ok) {
      // 到期日 / 标题 / 完成状态变了，系统日历里那条日程跟着改。
      await _ref.read(calendarSyncProvider).onCardSaved(board, target);
    }
    return ok;
  }

  /// 系统日历里改了/删了日程，把结果写回卡片到期日。
  ///
  /// 走 [updateCard]，所以会打一次正常的 PUT，并且触发日历同步把基线刷新——
  /// 这样同一轮对账不会因为「卡片变了」又反手把日历改回去。
  Future<bool> setCardDueFromCalendar(
    DeckBoard board,
    DeckCard card, {
    DateTime? due,
    bool clear = false,
  }) {
    return updateCard(
      board,
      card,
      dueDate: clear ? null : due,
      clearDueDate: clear,
    );
  }

  /// 标记完成 / 取消完成。Deck 用 `done` 这个时间戳表示状态，取消就是写 null。
  Future<bool> setCardDone(DeckBoard board, DeckCard card, bool done) =>
      updateCard(
        board,
        card,
        done: done ? DateTime.now() : null,
        clearDone: !done,
      );


  /// 把卡片移到 [toStack] 的第 [index] 个位置（不传就是末尾）。
  /// 拖拽和详情页里的「所属列」都走这里。
  Future<bool> moveCard(
    DeckBoard board,
    DeckCard card,
    DeckStack toStack, {
    int? index,
  }) async {
    // 先算出「不含这张卡的目标列」，插入位置才对得上（同列内拖动也适用）。
    final siblings =
        toStack.cards.where((c) => c.id != card.id).toList(growable: false);
    final at = (index ?? siblings.length).clamp(0, siblings.length);
    // Deck 的 order 是列内 0 起的序号。
    final order = at;
    DeckBoard mutate(DeckBoard b) {
      final moved = card.copyWith(stackId: toStack.id, order: order);
      final withoutCard = _replaceCard(b, card.stackId, card.id, (_) => null);
      final target = withoutCard.stackById(toStack.id);
      final rest = (target?.cards ?? const <DeckCard>[])
          .where((c) => c.id != card.id)
          .toList();
      final insertAt = at.clamp(0, rest.length);
      rest.insert(insertAt, moved);
      // 整列重排成 0..n-1，否则同列插入时序号会撞在一起、排序结果不稳定。
      for (var i = 0; i < rest.length; i++) {
        rest[i] = rest[i].copyWith(order: i);
      }
      return _replaceStack(
        withoutCard,
        toStack.id,
        (s) => s.copyWith(cards: rest),
      );
    }

    if (card.id < 0) {
      final queued = await _store?.findQueuedCreate(card.id);
      final body = Map<String, dynamic>.from(queued?.body ?? const {});
      body['order'] = order;
      return _rewriteQueued(
        board: board,
        localId: card.id,
        mutate: mutate,
        path: '/boards/${board.id}/stacks/${toStack.id}/cards',
        body: body,
      );
    }

    return _apply(
      board: board,
      mutate: mutate,
      op: PendingOp(
        method: 'PUT',
        // 注意：目标列只能在**路径**里给。Deck 的 reorder 路由带 {stackId}，
        // 框架会拿 URL 上的值去掉 body 里的同名参数，body 里写 stackId 没用。
        path:
            '/boards/${board.id}/stacks/${toStack.id}/cards/${card.id}/reorder',
        body: {'order': order, 'stackId': toStack.id},
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<bool> archiveCard(DeckBoard board, DeckCard card,
      {bool archived = true}) async {
    final target = card.copyWith(archived: archived);
    DeckBoard mutate(DeckBoard b) => _replaceCard(
          b,
          card.stackId,
          card.id,
          (c) => c.copyWith(archived: archived),
        );
    if (card.id < 0) {
      return _localOnly(board: board, mutate: mutate);
    }
    final ok = await _apply(
      board: board,
      mutate: mutate,
      op: PendingOp(
        method: 'PUT',
        path: '/boards/${board.id}/stacks/${card.stackId}/cards/${card.id}',
        body: target.toWriteBody(ownerFallback: _ownerFallback),
        createdAt: DateTime.now(),
      ),
    );
    if (ok) {
      await _ref.read(calendarSyncProvider).onCardSaved(board, target);
    }
    return ok;
  }

  Future<bool> deleteCard(DeckBoard board, DeckCard card) async {
    final store = _store;
    if (store == null) return false;
    DeckBoard mutate(DeckBoard b) =>
        _replaceCard(b, card.stackId, card.id, (_) => null);

    if (card.id < 0) {
      await store.dropQueuedCreate(card.id);
      await store.writeBoard(mutate(board));
      await _ref.read(syncControllerProvider.notifier).reload();
      _refresh();
      return true;
    }

    final ok = await _apply(
      board: board,
      mutate: mutate,
      op: PendingOp(
        method: 'DELETE',
        path: '/boards/${board.id}/stacks/${card.stackId}/cards/${card.id}',
        createdAt: DateTime.now(),
      ),
    );
    if (ok) {
      await _ref.read(calendarSyncProvider).onCardDeleted(card.id);
    }
    return ok;
  }

  // --- 板级设置（config，只在线上做） ---


  /// 删附件。附件不走离线队列——文件在服务器上，离线删没意义。
  /// 指派或取消负责人。只能在线做：Deck 的这两个动作不是幂等的，
  /// 排队重放很容易变成「已经指派过了」的 400，反而更乱。
  Future<bool> setAssignee(
    DeckBoard board,
    DeckCard card,
    String uid, {
    required bool assigned,
  }) async {
    final client = _client;
    final store = _store;
    if (client == null || store == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    try {
      if (assigned) {
        await client.assignUser(
          boardId: board.id,
          stackId: card.stackId,
          cardId: card.id,
          userId: uid,
        );
      } else {
        await client.unassignUser(
          boardId: board.id,
          stackId: card.stackId,
          cardId: card.id,
          userId: uid,
        );
      }
    } on DeckOfflineException {
      _ref.read(syncControllerProvider.notifier).markOffline();
      _banner(DeckStrings.current.errorNeedsNetwork);
      return false;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
    _ref.read(syncControllerProvider.notifier).markOnline();
    // 负责人不参与 lastModified 冲突检测，本地缓存直接改掉，别等整板刷新。
    final cached = await store.readBoard(board.id);
    if (cached != null) {
      await store.writeBoard(
        _replaceCard(cached.board, card.stackId, card.id, (c) {
          final users = [...c.assignedUsers];
          if (assigned) {
            if (!users.contains(uid)) users.add(uid);
          } else {
            users.remove(uid);
          }
          return c.copyWith(assignedUsers: users);
        }),
      );
    }
    _refresh();
    return true;
  }
}
