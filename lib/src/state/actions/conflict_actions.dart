// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_actions.dart';

mixin ConflictActions on ActionsBase {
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
}
