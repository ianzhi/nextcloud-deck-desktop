// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_actions.dart';

mixin ActionsBase {
  Ref get _ref;

  DeckClient? get _client => _ref.read(deckClientProvider);
  LocalStore? get _store => _ref.read(localStoreProvider);

  /// 当前账号是否为纯本地空间：所有写操作只落本机缓存库，不排队、不联网。
  bool get _isLocal => _ref.read(activeAccountProvider)?.isLocal ?? false;

  /// 新本地对象（卡片/列/评论）的负数 id。
  ///
  /// 走 [LocalStore.nextLocalId] 按库持久化的单调序列，不再用微秒时间戳：
  /// 连续新建时不会因同一微秒撞 id，重启后序列也继续递增。存储不可用时
  /// 退回时间戳负数兜底（正常创建流程会在 [_apply] 被拦下，这里只保证有值）。
  Future<int> _newLocalId() async {
    final store = _store;
    if (store == null) return -DateTime.now().microsecondsSinceEpoch;
    return store.nextLocalId();
  }

  void _banner(String message) =>
      _ref.read(panelErrorProvider.notifier).state = message;

  void _refresh() {
    _ref.invalidate(boardRemoteProvider);
    _ref.invalidate(boardsProvider);
  }

  /// 当前看板的可写副本：优先内存里那份，其次磁盘缓存。
  Future<DeckBoard?> _board(int boardId) async {
    final live = _ref.read(boardProvider).valueOrNull;
    if (live != null && live.id == boardId) return live;
    return (await _store?.readBoard(boardId))?.board;
  }

  /// 本地应用 + 排队 + 立刻尝试推送。
  ///
  /// 顺序是有讲究的：内存（乐观）→ 磁盘（本地副本）→ 队列（离线也不丢）→
  /// 推送。以前这里在写盘之后还要 `_refresh()`（invalidate 整条看板流），
  /// 于是改一张卡要连带「界面退回 loading、整板重读磁盘、再发一次整板 GET」。
  /// 现在把结果直接塞回状态；只有真正需要服务器权威结果的操作（建卡换真 id、
  /// 板级设置）才重拉，见 SyncController 与 _remote。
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

    final next = mutate(board);

    // 纯本地空间：没有服务器可同步，直接更新内存与磁盘即可。
    // 不写 pending_ops、不触发 flush，也不弹「已保存在本机」的离线提示——
    // 对本地空间而言这不是断网兜底，而是常态。
    if (_isLocal) {
      _publish(next);
      await store.writeBoard(next);
      return true;
    }

    _publish(next);
    await store.writeBoard(next);

    final pending = await store.enqueue(op);
    final sync = _ref.read(syncControllerProvider.notifier);
    await sync.setPending(pending);

    // 退出保留（密码已清、client 为 null）时 flush 会安全空转且不会把状态
    // 标成 offline；这里把「没有可用连接」一并视为离线，给用户已存本机的反馈。
    final hasClient = _ref.read(deckClientProvider) != null;
    if (hasClient && !_ref.read(syncControllerProvider).offline) {
      await sync.flush();
    }
    if (!hasClient || _ref.read(syncControllerProvider).offline) {
      _banner(DeckStrings.current.errorSavedLocally);
    }
    return true;
  }

  /// 把改好的整板推给界面。
  ///
  /// 只在看板状态已经在内存里（打开着、已拉到）时才接；还在 loading 时不插手，
  /// 让它拉完自然覆盖——否则会和那次拉取抢同一个 state。
  void _publish(DeckBoard next) {
    final current = _ref.read(boardRemoteProvider);
    if (current.hasValue) {
      _ref.read(boardRemoteProvider.notifier).applyLocal(next);
    }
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

    // 本地空间没有「排队中的创建请求」可改写，落盘即最终状态。
    if (_isLocal) {
      final next = mutate(board);
      _publish(next);
      await store.writeBoard(next);
      return true;
    }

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
