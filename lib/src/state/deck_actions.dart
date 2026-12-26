// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';

class DeckActions {
  DeckActions(this._ref);

  final Ref _ref;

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

  Future<void> selectBoard(int boardId) async {
    final account = _ref.read(activeAccountProvider);
    // 点的还是当前这块：什么都不用做（写设置会让下游 provider 全部重建）。
    final current = _ref.read(currentBoardIdProvider);
    if (current == boardId) return;
    _ref.read(selectedBoardIdProvider.notifier).state = boardId;
    if (account == null) return;
    await _ref.read(accountActionsProvider).rememberBoard(account.id, boardId);
  }

  // --- 看板（需要联网） ---

  /// 建一块看板，返回它的 id（失败返回 null）。
  ///
  /// 颜色能一起提给 `POST /boards`；到期提醒、日历这些板级 config 接口只能对
  /// 已存在的看板写，所以由调用方拿到 id 之后再补。
  Future<int?> createBoard(String title, {String color = '0082C9'}) async {
    final ok = await _remote((c) => c.createBoard(title, color: color));
    if (!ok) return null;
    final client = _client!;
    // 刚建完板清单一定变了，这里必然 200；万一服务端回 304 就当失败处理。
    final boards = await client.fetchBoards();
    await _store?.writeBoards(boards);
    final created = boards.where((b) => b.title == title).toList();
    if (created.isEmpty) return null;
    await selectBoard(created.first.id);
    return created.first.id;
  }

  Future<bool> renameBoard(DeckBoard board, String title) => _remote(
        (c) => c.updateBoard(
          boardId: board.id,
          title: title,
          color: board.color,
          archived: board.archived,
        ),
      );

  Future<bool> setBoardColor(DeckBoard board, String color) => _remote(
        (c) => c.updateBoard(
          boardId: board.id,
          title: board.title,
          color: color,
          archived: board.archived,
        ),
      );

  /// 归档 / 取消归档一块看板（Deck 的 `archived` 字段）。
  Future<bool> setBoardArchived(DeckBoard board, bool archived) => _remote(
        (c) => c.updateBoard(
          boardId: board.id,
          title: board.title,
          color: board.color,
          archived: archived,
        ),
      );

  // --- 成员与权限（需要联网，且要求 PERMISSION_MANAGE） ---

  /// 分享检索只是选人用的，失败当空结果，不弹错误条。
  Future<List<DeckSharee>> searchSharees(String term) async {
    final client = _client;
    if (client == null || term.trim().isEmpty) return const [];
    try {
      return await client.searchSharees(term.trim());
    } on DeckException {
      return const [];
    }
  }

  Future<bool> addBoardMember(
    DeckBoard board,
    DeckSharee sharee, {
    bool edit = true,
    bool share = false,
    bool manage = false,
  }) =>
      _remote((c) => c.addBoardAcl(
            boardId: board.id,
            type: sharee.type,
            participant: sharee.value,
            permissionEdit: edit,
            permissionShare: share,
            permissionManage: manage,
          ));

  Future<bool> updateBoardMember(
    DeckBoard board,
    DeckAcl acl, {
    required bool edit,
    required bool share,
    required bool manage,
  }) =>
      _remote((c) => c.updateBoardAcl(
            boardId: board.id,
            aclId: acl.id,
            permissionEdit: edit,
            permissionShare: share,
            permissionManage: manage,
          ));

  Future<bool> removeBoardMember(DeckBoard board, DeckAcl acl) =>
      _remote((c) => c.deleteBoardAcl(boardId: board.id, aclId: acl.id));

  // --- 标签（需要联网；标签是板的属性，改完重拉一次板就行） ---

  Future<bool> createBoardLabel(
    DeckBoard board,
    String title,
    String color,
  ) =>
      _remote(
          (c) => c.createLabel(boardId: board.id, title: title, color: color));

  Future<bool> updateBoardLabel(
    DeckBoard board,
    DeckLabel label, {
    required String title,
    required String color,
  }) =>
      _remote((c) => c.updateLabel(
            boardId: board.id,
            labelId: label.id,
            title: title,
            color: color,
          ));

  Future<bool> deleteBoardLabel(DeckBoard board, DeckLabel label) async {
    final ok = await _remote(
        (c) => c.deleteLabel(boardId: board.id, labelId: label.id));
    if (!ok) return false;
    await _stripLabelFromCache(board.id, label.id);
    return true;
  }

  /// 服务端删标签会把所有卡片上的引用一起清掉；本地缓存也要跟着清，
  /// 否则断网重开还能看到已经不存在于服务器的标签。
  Future<void> _stripLabelFromCache(int boardId, int labelId) async {
    final store = _store;
    if (store == null) return;
    final board = (await store.readBoard(boardId))?.board;
    if (board == null) return;
    final stacks = [
      for (final stack in board.stacks)
        stack.copyWith(cards: [
          for (final card in stack.cards)
            card.labels.any((l) => l.id == labelId)
                ? card.copyWith(
                    labels: card.labels.where((l) => l.id != labelId).toList())
                : card,
        ]),
    ];
    await store.writeBoard(board.copyWith(
      labels: board.labels.where((l) => l.id != labelId).toList(),
      stacks: stacks,
    ));
    _refresh();
  }

  /// 本地搜索：直接查账号缓存库里的卡片（标题 + 描述）。
  ///
  /// 不碰网络：断网时也能搜，代价是只覆盖已经缓存过的看板，界面里要写明。
  // --- 未能同步的改动（冲突选择） ---

  /// 「用我的版本」：把被拒绝的请求原样再排一次队并立刻推。
  /// 服务器上的内容会被这次 PUT 覆盖成本地这份。
  Future<void> retryConflict(FailedOp conflict) async {
    final store = _store;
    if (store == null) return;
    final ops = await store.readQueue();
    // 先把请求挪回队列，再从失败表里删：中途崩了宁可重复一条待发操作，
    // 也不要两边都没了。
    await store.writeQueue([...ops, conflict.op]);
    await _ref.read(conflictsProvider.notifier).forget(conflict);
    final sync = _ref.read(syncControllerProvider.notifier);
    await sync.setPending(ops.length + 1);
    _refresh();
    await sync.flush();
  }

  /// 「用服务器版本」：丢掉这条本地改动，再看板重拉一次。
  Future<void> discardConflict(FailedOp conflict) async {
    await _ref.read(conflictsProvider.notifier).forget(conflict);
    _refresh();
  }

  Future<void> discardAllConflicts() async {
    if (_ref.read(conflictsProvider).isEmpty) return;
    await _ref.read(conflictsProvider.notifier).clear();
    _refresh();
  }

  Future<List<CardHit>> searchLocal(String query, {int? boardId}) async {
    final store = _store;
    if (store == null) return const [];
    return store.searchCardHits(query, boardId: boardId);
  }

  Future<bool> deleteBoard(DeckBoard board) async {
    final ok = await _remote((c) => c.deleteBoard(board.id));
    if (!ok) return false;

    final store = _store;
    await store?.deleteBoard(board.id);
    if (store != null) {
      // 清单缓存里也要摘掉这一行：删完立刻重开应用，不能还看到它。
      final cached = await store.readBoards();
      if (cached != null) {
        await store.writeBoards(
          cached.boards.where((b) => b.id != board.id).toList(),
          fetchedAt: cached.fetchedAt,
        );
      }
    }
    if (_ref.read(selectedBoardIdProvider) == board.id) {
      _ref.read(selectedBoardIdProvider.notifier).state = null;
    }
    // 账号记忆里如果存的是刚删掉的看板，顺手清掉，免得下次启动落到一个空壳。
    final account = _ref.read(activeAccountProvider);
    if (account != null && account.lastBoardId == board.id) {
      await _ref.read(accountActionsProvider).rememberBoard(account.id, null);
    }
    _ref.invalidate(boardsProvider);
    _ref.invalidate(boardProvider);
    return true;
  }

  /// 从回收站恢复一块看板。
  ///
  /// 恢复后清单要重拉：服务端那块板的 stacks 还都在，但本地缓存早被删掉了。
  Future<bool> restoreBoard(DeckBoard board) async {
    final ok = await _remote((c) => c.restoreBoard(board.id));
    if (!ok) return false;
    _ref.invalidate(boardsProvider);
    return true;
  }

  // --- 列（本地优先） ---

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

  /// 改一项板设置。config 写是可回读的状态，离线排队重放容易盖掉别处的改动，
  /// 所以只在线做，失败直接提示。
  Future<bool> setBoardSetting(
      DeckBoard board, String key, Object? value) async {
    final client = _ref.read(deckClientProvider);
    if (client == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    try {
      await client.setBoardConfig(board.id, key, value);
      _ref.read(syncControllerProvider.notifier).markOnline();
      _ref.invalidate(boardConfigProvider(board.id));
      // 顺带把板详情里的那份也刷新：日历/提醒会跟着语言之外的地方显示。
      _ref.invalidate(boardProvider);
      return true;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
  }

  // --- 评论（本地优先，走 OCS 前缀） ---

  Future<bool> addComment(int cardId, String message,
      {int parentId = 0}) async {
    final store = _store;
    if (store == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    if (message.runes.length > deckCommentMaxLength) {
      _banner(DeckStrings.current.errorCommentTooLong(deckCommentMaxLength));
      return false;
    }
    final account = _ref.read(activeAccountProvider);
    final localId = -DateTime.now().microsecondsSinceEpoch;
    final local = DeckComment(
      id: localId,
      cardId: cardId,
      message: message,
      actorId: account?.username ?? '',
      actorDisplayName: account?.label ?? DeckStrings.current.me,
      parentId: parentId,
      createdAt: DateTime.now(),
      pending: true,
    );
    final cached = await store.readComments(cardId);
    await store.writeComments(cardId, [...?cached?.comments, local]);

    final pending = await store.enqueue(PendingOp(
      method: 'POST',
      path: '/cards/$cardId/comments',
      body: {
        'message': message,
        if (parentId != 0) 'parentId': parentId,
      },
      createdAt: DateTime.now(),
      localId: localId,
      ocs: true,
    ));
    final sync = _ref.read(syncControllerProvider.notifier);
    await sync.setPending(pending);
    _ref.invalidate(commentsProvider(cardId));

    if (!_ref.read(syncControllerProvider).offline) {
      await sync.flush();
      _ref.invalidate(commentsProvider(cardId));
    }
    if (_ref.read(syncControllerProvider).offline) {
      _banner(DeckStrings.current.errorCommentQueued);
    }
    return true;
  }

  /// 改评论。只在线上做：改的是服务器上已有的那条，离线排队重放容易盖掉
  /// 别人后来写的内容，失败就直接提示。
  /// 改完返回服务端那条（UI 用它替换列表里的旧内容）；失败返回 null。
  Future<DeckComment?> editComment(
      int cardId, DeckComment comment, String message) async {
    final client = _ref.read(deckClientProvider);
    final store = _store;
    if (client == null || store == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return null;
    }
    final text = message.trim();
    if (text.isEmpty) return null;
    if (text == comment.message) return comment;
    if (text.runes.length > deckCommentMaxLength) {
      _banner(DeckStrings.current.errorCommentTooLong(deckCommentMaxLength));
      return null;
    }
    try {
      final updated = await client.updateComment(cardId, comment.id, text);
      final cached = await store.readComments(cardId);
      if (cached != null) {
        await store.writeComments(
          cardId,
          cached.comments.map((c) => c.id == updated.id ? updated : c).toList(),
        );
      }
      _ref.read(syncControllerProvider.notifier).markOnline();
      _ref.invalidate(commentsProvider(cardId));
      return updated;
    } on DeckException catch (e) {
      _banner(e.message);
      return null;
    }
  }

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

  /// 上传附件。附件不上离线队列：内容是二进制，队列只存 JSON，
  /// 断网时直接提示，别让用户以为传上去了。
  Future<bool> uploadAttachment(
    DeckBoard board,
    DeckCard card, {
    required String fileName,
    required List<int> bytes,
  }) async {
    final client = _client;
    if (client == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    if (card.id < 0) {
      _banner(DeckStrings.current.uploadNeedsSyncedCard);
      return false;
    }
    try {
      await client.uploadAttachment(
        boardId: board.id,
        stackId: card.stackId,
        cardId: card.id,
        fileName: fileName,
        bytes: bytes,
      );
    } on DeckOfflineException {
      _ref.read(syncControllerProvider.notifier).markOffline();
      _banner(DeckStrings.current.errorCommentRequiresNetwork);
      return false;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
    _ref.read(syncControllerProvider.notifier).markOnline();
    _ref.invalidate(attachmentsProvider(card.id));
    _banner(DeckStrings.current.uploadedAttachment(fileName));
    return true;
  }

  /// 把网盘里已有的文件挂到卡片上（官方网页端的「Share from Files」）。
  ///
  /// 不是上传：Deck 用 share_type=12 的分享表示「文件型附件」，所以原件
  /// 留在网盘原位，卡片里点开就是同一个文件。
  Future<bool> attachFileFromFiles(
    DeckBoard board,
    DeckCard card, {
    required String fileName,
    required String path,
  }) async {
    final client = _client;
    if (client == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    if (card.id < 0) {
      _banner(DeckStrings.current.uploadNeedsSyncedCard);
      return false;
    }
    try {
      await client.shareFileWithCard(cardId: card.id, path: path);
    } on DeckOfflineException {
      _ref.read(syncControllerProvider.notifier).markOffline();
      _banner(DeckStrings.current.errorNeedsNetwork);
      return false;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
    _ref.read(syncControllerProvider.notifier).markOnline();
    _ref.invalidate(attachmentsProvider(card.id));
    _banner(DeckStrings.current.sharedAttachment(fileName));
    return true;
  }

  Future<bool> deleteAttachment(
    DeckBoard board,
    DeckCard card,
    DeckAttachment attachment,
  ) async {
    final client = _client;
    final store = _store;
    if (client == null || store == null) return false;
    try {
      await client.deleteAttachment(
        boardId: board.id,
        stackId: card.stackId,
        cardId: card.id,
        attachmentId: attachment.id,
        type: attachment.type,
      );
    } on DeckOfflineException {
      _ref.read(syncControllerProvider.notifier).markOffline();
      _banner(DeckStrings.current.errorCommentRequiresNetwork);
      return false;
    } catch (e) {
      _banner(DeckStrings.current.errorDeleteAttachment(e));
      return false;
    }
    // 本地缓存里的卡片同步减掉这一条，别等下次整板刷新。
    final cached = await store.readBoard(board.id);
    if (cached != null) {
      await store.writeBoard(
        _replaceCard(cached.board, card.stackId, card.id, (c) {
          return c.copyWith(
            attachments:
                c.attachments.where((a) => a.id != attachment.id).toList(),
            attachmentCount: (c.attachmentCount - 1).clamp(0, 1 << 30),
          );
        }),
      );
    }
    _ref.invalidate(attachmentsProvider(card.id));
    _ref.invalidate(boardProvider);
    _ref.invalidate(boardsProvider);
    return true;
  }

  /// 恢复一个被软删的附件。只在线上做——附件在服务器上，本地改了也没用。
  Future<bool> restoreAttachment(
    DeckBoard board,
    DeckCard card,
    DeckAttachment attachment,
  ) async {
    final client = _client;
    if (client == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    try {
      await client.restoreAttachment(
        boardId: board.id,
        stackId: card.stackId,
        cardId: card.id,
        attachmentId: attachment.id,
        type: attachment.type,
      );
    } on DeckOfflineException {
      _ref.read(syncControllerProvider.notifier).markOffline();
      _banner(DeckStrings.current.errorNeedsNetwork);
      return false;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
    _ref.read(syncControllerProvider.notifier).markOnline();
    _ref.invalidate(attachmentsProvider(card.id));
    _ref.invalidate(boardProvider);
    return true;
  }

  /// 恢复归档的列：`PUT /boards/{id}/stacks/{sid}` 把 `archived` 置回 false。
  Future<bool> restoreStack(DeckBoard board, DeckStack stack) async {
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
    _ref.invalidate(boardProvider);
    _ref.invalidate(boardsProvider);
    return true;
  }

  Future<bool> deleteComment(int cardId, DeckComment comment) async {
    final store = _store;
    if (store == null) return false;

    Future<void> dropFromCache() async {
      final cached = await store.readComments(cardId);
      if (cached == null) return;
      await store.writeComments(
        cardId,
        cached.comments.where((c) => c.id != comment.id).toList(),
      );
    }

    if (comment.id < 0) {
      // 还没发出去的评论：撤掉那条 POST 就行。
      await store.dropQueuedCreate(comment.id);
      await dropFromCache();
      await _ref.read(syncControllerProvider.notifier).reload();
      _ref.invalidate(commentsProvider(cardId));
      return true;
    }

    await dropFromCache();
    final pending = await store.enqueue(PendingOp(
      method: 'DELETE',
      path: '/cards/$cardId/comments/${comment.id}',
      createdAt: DateTime.now(),
      ocs: true,
    ));
    final sync = _ref.read(syncControllerProvider.notifier);
    await sync.setPending(pending);
    _ref.invalidate(commentsProvider(cardId));
    if (!_ref.read(syncControllerProvider).offline) {
      await sync.flush();
      _ref.invalidate(commentsProvider(cardId));
    }
    return true;
  }

  // --- 内部 ---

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

DeckBoard _withStacks(DeckBoard board, List<DeckStack> stacks) => DeckBoard(
      id: board.id,
      title: board.title,
      color: board.color,
      archived: board.archived,
      labels: board.labels,
      stacks: stacks,
    );

DeckBoard _replaceStack(
  DeckBoard board,
  int stackId,
  DeckStack Function(DeckStack stack) fn,
) =>
    _withStacks(board, [
      for (final stack in board.stacks)
        if (stack.id == stackId) fn(stack) else stack,
    ]);

/// [fn] 返回 null 表示把这张卡片从列里去掉。
DeckBoard _replaceCard(
  DeckBoard board,
  int stackId,
  int cardId,
  DeckCard? Function(DeckCard card) fn,
) =>
    _replaceStack(board, stackId, (stack) {
      final cards = <DeckCard>[];
      for (final card in stack.cards) {
        if (card.id == cardId) {
          final next = fn(card);
          if (next != null) cards.add(next);
        } else {
          cards.add(card);
        }
      }
      return stack.copyWith(cards: cards);
    });
