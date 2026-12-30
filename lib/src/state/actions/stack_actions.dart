// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_actions.dart';

mixin StackActions on ActionsBase {
  Future<bool> createStack(DeckBoard board, String title) async {
    // order 0 起，新列排在最后。
    final order = board.stacks.length;
    final localId = -DateTime.now().microsecondsSinceEpoch;
    final stack =
        DeckStack(id: localId, title: title, boardId: board.id, order: order);
    return _apply(
      board: board,
      mutate: (b) => _withStacks(b, [...b.stacks, stack]),
      op: PendingOp(
        method: 'POST',
        path: '/boards/${board.id}/stacks',
        body: {'title': title, 'order': order},
        createdAt: DateTime.now(),
        localId: localId,
      ),
    );
  }

  Future<bool> renameStack(
      DeckBoard board, DeckStack stack, String title) async {
    final next = stack.copyWith(title: title);
    DeckBoard mutate(DeckBoard b) => _replaceStack(b, stack.id, (_) => next);
    if (stack.id < 0) {
      return _rewriteQueued(
        board: board,
        localId: stack.id,
        mutate: mutate,
        body: {'title': title, 'order': stack.order},
      );
    }
    return _apply(
      board: board,
      mutate: mutate,
      op: PendingOp(
        method: 'PUT',
        path: '/boards/${board.id}/stacks/${stack.id}',
        body: {
          'title': title,
          'order': stack.order,
          'archived': stack.archived,
        },
        createdAt: DateTime.now(),
      ),
    );
  }

  /// 把列拖到第 [toIndex] 位（0 起）。Deck 里列顺序就是 stack.order，0 起的序号。
  Future<bool> moveStack(DeckBoard board, DeckStack stack, int toIndex) {
    final others = board.stacks.where((s) => s.id != stack.id).toList();
    final at = toIndex.clamp(0, others.length);
    // 位置没变就别发请求。
    final from = board.activeStacks.indexWhere((s) => s.id == stack.id);
    if (from == at) return Future.value(true);
    final ordered = [...others]..insert(at, stack);
    DeckBoard mutate(DeckBoard b) {
      final byId = <int, int>{
        for (var i = 0; i < ordered.length; i++) ordered[i].id: i,
      };
      return _withStacks(b, [
        for (final s in b.stacks) s.copyWith(order: byId[s.id] ?? s.order),
      ]);
    }

    if (stack.id < 0) {
      return _rewriteQueued(
        board: board,
        localId: stack.id,
        mutate: mutate,
        body: {'title': stack.title, 'order': at},
      );
    }
    return _apply(
      board: board,
      mutate: mutate,
      op: PendingOp(
        method: 'PUT',
        // 列的顺序接口没有 board 前缀，走的是不带 api/v1.0 的老路由。
        path: '/stacks/${stack.id}/reorder',
        body: {'order': at},
        legacy: true,
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<bool> deleteStack(DeckBoard board, DeckStack stack) async {
    final store = _store;
    if (store == null) return false;
    DeckBoard mutate(DeckBoard b) =>
        _withStacks(b, b.stacks.where((s) => s.id != stack.id).toList());

    if (stack.id < 0) {
      await store.dropQueuedCreate(stack.id);
      await store.writeBoard(mutate(board));
      await _ref.read(syncControllerProvider.notifier).reload();
      _refresh();
      return true;
    }

    return _apply(
      board: board,
      mutate: mutate,
      op: PendingOp(
        method: 'DELETE',
        path: '/boards/${board.id}/stacks/${stack.id}',
        createdAt: DateTime.now(),
      ),
    );
  }

  /// Deck 的「归档这一列」= 把列里所有卡片归档，列本身保留。
  Future<bool> archiveStackCards(DeckBoard board, DeckStack stack) {
    DeckBoard mutate(DeckBoard b) => _replaceStack(
          b,
          stack.id,
          (s) => s.copyWith(
            cards: [for (final c in s.cards) c.copyWith(archived: true)],
          ),
        );
    if (stack.id < 0) {
      // 列还没上服务器，归档先只落本地。
      return _localOnly(board: board, mutate: mutate);
    }
    return _apply(
      board: board,
      mutate: mutate,
      op: PendingOp(
        method: 'POST',
        path: '/boards/${board.id}/stacks/${stack.id}/archive',
        createdAt: DateTime.now(),
      ),
    );
  }

  // --- 卡片（本地优先） ---


  /// 恢复归档的列：`PUT /boards/{id}/stacks/{sid}` 把 `archived` 置回 false。
  Future<bool> restoreStack(DeckBoard board, DeckStack stack) async {
    if (_isLocal) {
      final next = _replaceStack(
          board, stack.id, (s) => s.copyWith(archived: false));
      _publish(next);
      await _store?.writeBoard(next);
      _ref.invalidate(archivedStacksProvider(board.id));
      _refresh();
      return true;
    }
    final client = _client;
    if (client == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    try {
      await client.updateStack(
          boardId: board.id, stack: stack, archived: false);
    } on DeckOfflineException {
      _ref.read(syncControllerProvider.notifier).markOffline();
      _banner(DeckStrings.current.errorNeedsNetwork);
      return false;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
    _ref.read(syncControllerProvider.notifier).markOnline();
    _ref.invalidate(archivedStacksProvider(board.id));
    _ref.invalidate(boardRemoteProvider);
    _ref.invalidate(boardsProvider);
    return true;
  }
}
