// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_actions.dart';

mixin ActionsBase {
  Ref get _ref;

  DeckClient? get _client => _ref.read(deckClientProvider);
  LocalStore? get _store => _ref.read(localStoreProvider);

  void _banner(String message) =>
      _ref.read(panelErrorProvider.notifier).state = message;

  void _refresh() {
    _ref.invalidate(boardProvider);
    _ref.invalidate(boardsProvider);
  }

  /// 当前看板的可写副本：优先内存里那份，其次磁盘缓存。
  Future<DeckBoard?> _board(int boardId) async {
    final live = _ref.read(boardProvider).valueOrNull;
    if (live != null && live.id == boardId) return live;
    return (await _store?.readBoard(boardId))?.board;
  }

  /// 本地应用 + 排队 + 立刻尝试推送。
  Future<bool> _apply({
    required DeckBoard board,
    required DeckBoard Function(DeckBoard board) mutate,
    required PendingOp op,
  }) async {
    final store = _store;
    if (store == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }

    await store.writeBoard(mutate(board));
    final pending = await store.enqueue(op);
    final sync = _ref.read(syncControllerProvider.notifier);
    await sync.setPending(pending);
    _refresh();

    if (!_ref.read(syncControllerProvider).offline) {
      await sync.flush();
    }
    if (_ref.read(syncControllerProvider).offline) {
      _banner(DeckStrings.current.errorSavedLocally);
    }
    return true;
  }

  /// 看板级操作：必须联网，失败直接报错。
  Future<bool> _remote(Future<void> Function(DeckClient client) body) async {
    final client = _client;
    if (client == null) return false;
    _ref.read(panelErrorProvider.notifier).state = null;
    try {
      await body(client);
      _refresh();
      _ref.read(syncControllerProvider.notifier).markOnline();
      return true;
    } on DeckOfflineException {
      _banner(DeckStrings.current.errorNeedsNetwork);
      return false;
    } on DeckConflictException catch (e) {
      _refresh();
      _banner(e.message);
      return false;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
  }


  /// Deck 的卡片 PUT 不认 `labels` 字段，标签只能走 assignLabel / removeLabel。
  Future<void> _syncLabels(
    DeckBoard board,
    DeckCard card,
    List<DeckLabel> next,
  ) async {
    if (card.id < 0) return;
    final before = card.labels.map((l) => l.id).toSet();
    final after = next.map((l) => l.id).toSet();
    for (final id in after.difference(before)) {
      await _apply(
        board: board,
        mutate: (b) => b,
        op: PendingOp(
          method: 'PUT',
          path:
              '/boards/${board.id}/stacks/${card.stackId}/cards/${card.id}/assignLabel',
          body: {'labelId': id},
          createdAt: DateTime.now(),
        ),
      );
    }
    for (final id in before.difference(after)) {
      await _apply(
        board: board,
        mutate: (b) => b,
        op: PendingOp(
          method: 'PUT',
          path:
              '/boards/${board.id}/stacks/${card.stackId}/cards/${card.id}/removeLabel',
          body: {'labelId': id},
          createdAt: DateTime.now(),
        ),
      );
    }
  }

  /// 卡片更新接口要求带 owner；老的本地缓存里可能没有，用当前账号兜底。
  String get _ownerFallback => _ref.read(activeAccountProvider)?.username ?? '';


  /// 对象还没同步过：只改本地 + 改排队中的 POST，不新增请求。
  Future<bool> _rewriteQueued({
    required DeckBoard board,
    required int localId,
    required DeckBoard Function(DeckBoard) mutate,
    Map<String, dynamic>? body,
    String? path,
  }) async {
    final store = _store;
    if (store == null) return false;
    await store.writeBoard(mutate(board));
    await store.updateQueuedCreate(localId, path: path, body: body);
    await _ref.read(syncControllerProvider.notifier).reload();
    _refresh();
    return true;
  }

  /// 只在本地生效（服务器上还没有这个对象，没什么可发的）。
  Future<bool> _localOnly({
    required DeckBoard board,
    required DeckBoard Function(DeckBoard) mutate,
  }) async {
    final store = _store;
    if (store == null) return false;
    await store.writeBoard(mutate(board));
    _refresh();
    return true;
  }
}
