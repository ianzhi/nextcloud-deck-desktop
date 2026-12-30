// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_actions.dart';

mixin BoardActions on ActionsBase {
  Future<void> selectBoard(int boardId) async {
    final account = _ref.read(activeAccountProvider);
    // 点的还是当前这块：什么都不用做（写设置会让下游 provider 全部重建）。
    final current = _ref.read(currentBoardIdProvider);
    if (current == boardId) return;
    _ref.read(selectedBoardIdProvider.notifier).state = boardId;
    // 筛选是不按看板记住的临时视野：真正切到另一块板时清空，避免把 A 板的
    // 标签 / 负责人条件带到 B 板（标签 id 不同，会表现为莫名的 0 命中）。
    // 看板模式（列 / 到期 / 时间线）属于全局视图偏好，保留。
    _ref.read(cardFiltersProvider.notifier).state = const CardFilters();
    // 筛选都清空了，激活的已保存视图会话也一并退出。
    _ref.read(activeSavedViewProvider.notifier).state = null;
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
    _ref.invalidate(boardRemoteProvider);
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
      _ref.invalidate(boardRemoteProvider);
      return true;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
  }

  // --- 评论（本地优先，走 OCS 前缀） ---
}
