// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckBoardsApi on DeckClientBase {
  // ---------------------------------------------------------------- 看板

  /// 看板清单。
  ///
  /// [details] 为真时带上 `?details=true`，服务端一次把 labels / stacks /
  /// users / acl 一起塞回来（首屏刷新用，省掉每块板各拉一次的往返）。
  /// 默认仍是轻量版：只拉标题和权限，进入某块板时再取详情。
  Future<List<DeckBoard>> fetchBoards({bool details = false}) async {
    // 清单带 ETag：没变就是 304，直接把缓存那份交还给上层（[DeckNotModified]）。
    final res = await _conditionalGet(
      '/boards',
      key: details ? 'boards.details' : 'boards',
      query: details ? const {'details': 'true'} : null,
    );
    if (res == null) throw const DeckNotModified();
    final data = res.data;
    final boards = DeckClientBase._asList(data)
        .map(DeckClientBase._asMap)
        // Deck 删看板是软删除，`/boards` 仍然把回收站里的看板吐出来，
        // 只是 `deletedAt` 有值；不过滤的话删完一刷新又回来了。
        .where((m) {
          final deleted = m['deletedAt'];
          return deleted == null || deleted == 0 || deleted == '0';
        })
        .map((m) => DeckBoard.fromJson(m, withStacks: details))
        .toList()
      ..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return boards;
  }

  /// 回收站里的看板。
  ///
  /// 和 [fetchBoards] 同一个接口的另一半：`DELETE /boards/{id}` 只是打上
  /// `deletedAt`，这些记录仍然会随 `/boards` 一起返回，只是被上面过滤掉了。
  Future<List<DeckBoard>> fetchDeletedBoards() async {
    final data = await _get('/boards');
    final boards = DeckClientBase._asList(data)
        .map(DeckClientBase._asMap)
        .where((m) {
          final deleted = m['deletedAt'];
          return deleted != null && deleted != 0 && deleted != '0';
        })
        .map((m) => DeckBoard.fromJson(m, withStacks: false))
        .toList()
      // 最近删的排前面，方便找回刚手滑删掉的那块。
      ..sort((a, b) => (b.deletedAt ?? DateTime(0))
          .compareTo(a.deletedAt ?? DateTime(0)));
    return boards;
  }

  /// 撤销删除（服务端 `board_api#undo_delete`）。
  Future<void> restoreBoard(int boardId) async {
    await _post('/boards/$boardId/undo_delete');
  }

  /// 看板详情。
  ///
  /// 注意：Deck 的 `GET /boards/{id}` **只返回看板元数据**（title / color /
  /// labels / permissions），列和卡片是另一个接口 `GET /boards/{id}/stacks`。
  /// 只调前者会得到一块没有任何列的空看板，所以这里必须两个都拉再合并。
  /// [cached] 是本地缓存里这块板的上一次快照。
  ///
  /// 传进来能省一个来回：某个接口 304 说明「和上次一样」，那上次的正文就是
  /// 缓存里这一份，不用再补拉一次。缓存是每次拉完立刻写的，和 ETag 同步。
  Future<DeckBoard> fetchBoard(int boardId, {DeckBoard? cached}) async {
    // 两个接口各带各的 ETag。都 304 才是「这块板真没变」，抛
    // [DeckNotModified] 让上层继续用缓存；只中一个就补拉另一个
    // （子元素变了父级 ETag 也会变，但反过来不成立）。
    final metaKey = 'board.$boardId';
    final stacksKey = 'stacks.$boardId';
    // 两个请求互不依赖，**并发发**：串行时一次看板要等两个来回，实测这两笔
    // 各占一半时间（fetch 617ms 里有 300ms 是纯等待）。并发只花一个来回。
    final both = await Future.wait([
      _conditionalGet('/boards/$boardId', key: metaKey),
      _conditionalGet('/boards/$boardId/stacks', key: stacksKey),
    ]);
    final meta = both[0];
    final stacksRes = both[1];
    if (meta == null && stacksRes == null) throw const DeckNotModified();
    // 只中一边就补另一边：父子 ETag 会一起变，反过来不一定，不能直接复用。
    // 但要补的正文其实就在缓存里（304 等于「和缓存那份一样」），不用再跑一趟；
    // 只有没有缓存时才真发请求。两边都要补时同样并发，还是只花一个来回。
    final refilled = await Future.wait([
      if (meta != null)
        Future.value(meta.data)
      else if (cached != null)
        Future.value(cached.toJson())
      else
        _get('/boards/$boardId'),
      if (stacksRes != null)
        Future.value(stacksRes.data)
      else if (cached != null)
        Future.value([for (final stack in cached.stacks) stack.toJson()])
      else
        _get('/boards/$boardId/stacks'),
    ]);
    final metaData = refilled[0];
    final stacksData = refilled[1];
    final board = DeckBoard.fromJson(DeckClientBase._asMap(metaData), withStacks: false);

    final stacks = <DeckStack>[
      ...board.stacks,
      for (final item in DeckClientBase._asList(stacksData))
        if (item is Map)
          DeckStack.fromJson(Map<String, dynamic>.from(item), boardId: boardId),
    ];
    // 极少数版本详情里也带 stacks，按 id 去重。
    final byId = <int, DeckStack>{};
    for (final stack in stacks) {
      byId.putIfAbsent(stack.id, () => stack);
    }

    return DeckBoard(
      id: board.id,
      title: board.title,
      color: board.color,
      archived: board.archived,
      labels: board.labels,
      stacks: byId.values.toList(),
      // 权限、ACL、成员、设置只在元数据接口里，合并 stacks 时别丢掉，
      // 否则上层永远看不到 PERMISSION_MANAGE。
      ownerUid: board.ownerUid,
      permissions: board.permissions,
      acl: board.acl,
      members: board.members,
      settings: board.settings,
    );
  }

  Future<DeckBoard> createBoard(String title, {String color = '0082C9'}) async {
    final data = await _post('/boards', body: {'title': title, 'color': color});
    return DeckBoard.fromJson(DeckClientBase._asMap(data), withStacks: false);
  }

  Future<DeckBoard> updateBoard({
    required int boardId,
    required String title,
    required String color,
    bool archived = false,
  }) async {
    final data = await _put('/boards/$boardId',
        body: {'title': title, 'color': color, 'archived': archived});
    return DeckBoard.fromJson(DeckClientBase._asMap(data), withStacks: false);
  }

  Future<void> deleteBoard(int boardId) async {
    await _delete('/boards/$boardId');
  }
}
