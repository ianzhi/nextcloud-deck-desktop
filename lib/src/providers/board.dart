// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/board_session.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/perf.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';

/// 当前打开的看板。null 时回落到账号记忆的 lastBoardId。
final selectedBoardIdProvider = StateProvider<int?>((ref) => null);

/// 真正要展示的看板 id：显式选中的优先，否则回落到当前账号记住的那块。
final currentBoardIdProvider = Provider<int?>(
  (ref) =>
      ref.watch(selectedBoardIdProvider) ??
      ref.watch(activeAccountProvider)?.lastBoardId,
);

/// 看板清单：先出本地缓存（秒开、离线也能看），再出服务器结果。
final boardsProvider = StreamProvider<List<DeckBoard>>((ref) async* {
  final client = ref.watch(deckClientProvider);
  final store = ref.watch(localStoreProvider);
  final sync = ref.read(syncControllerProvider.notifier);
  if (client == null) {
    // 两种情况都以本机库为准：
    // - 纯本地空间：本来就没有服务器，写操作后 invalidate 触发重读；
    // - 退出保留的服务器账号（密码已清）：缓存看板仍要可见，不能给空列表让
    //   用户误以为退出把数据删了；重登后下面的联网分支会重新拉取覆盖。
    final cached = await store?.readBoards();
    yield cached?.boards ?? const [];
    return;
  }

  final cacheSpan = Perf.span('list.cache');
  final cached = await store?.readBoards();
  cacheSpan.end(note: 'n=${cached?.boards.length ?? 0}');
  if (cached != null && cached.boards.isNotEmpty) {
    yield cached.boards;
  }

  final fetchSpan = Perf.span('list.fetch');
  try {
    final fresh = await client.fetchBoards();
    await store?.writeBoards(fresh);
    sync.markOnline();
    fetchSpan.end(note: 'n=${fresh.length}');
    yield fresh;
  } on DeckNotModified {
    // 304：手里那份缓存就是最新的，什么都不用改。
    sync.markOnline();
  } on DeckOfflineException {
    sync.markOffline();
    if (cached == null || cached.boards.isEmpty) rethrow;
    // 有缓存就继续用缓存的，不要给用户一个红色错误页。
  } on DeckException catch (e) {
    // 网关 502 / 后端 503 也一样：网是通的，只是对面答不上来。
    // 手里有缓存就照常显示，只在同步条上说明「服务器不可用」。
    if (!e.isServerUnavailable) rethrow;
    sync.markServerDown(e.statusCode!);
    if (cached == null || cached.boards.isEmpty) rethrow;
  }
});

/// 一块板的设置（`notify-due` / `calendar` / …）。
///
/// 板详情里不一定带 `settings` 段，所以单独去 config 路由拿；拿不到就返回
/// null，界面退回板详情里那份（老服务端可能整段没有）。离线读失败不当错误，
/// 设置页没必要因为断网整片报红。
// 跟着板设置面板/看板页走：关掉就释放，下次打开重拉。
final boardConfigProvider = FutureProvider.autoDispose
    .family<DeckBoardSettings?, int>((ref, boardId) async {
  final client = ref.watch(deckClientProvider);
  if (client == null) return null;
  try {
    final config = await client.fetchBoardConfig(boardId);
    ref.read(syncControllerProvider.notifier).markOnline();
    return DeckBoardSettings.fromJson(config);
  } on DeckException {
    return null;
  }
});

/// 看板会话：谁在看这块板。
///
/// 界面（看板页）watch 它一下即可——provider 随当前看板重建、随页面销毁，
/// 正好对应「打开登记、离开注销」；没被 watch 时什么都不做。
/// 不放在 [boardProvider] 里面：那条流是懒启动的，`onDispose` 可能在 provider
/// 已经销毁之后才被调用。
final boardSessionProvider = Provider<void>((ref) {
  // widget 测试里不登记：这条请求是纯副作用的，进了测试就会留下一个
  // 跑不完的 dio 定时器，把「没有挂起定时器」的断言拱掉。
  if (Platform.environment['FLUTTER_TEST'] == 'true') return;
  final client = ref.watch(deckClientProvider);
  final boardId = ref.watch(currentBoardIdProvider);
  if (client == null || boardId == null) return;
  final session = BoardSession(client: client, boardId: boardId);
  unawaited(session.start());
  ref.onDispose(() => unawaited(session.close()));
});

/// 当前看板的磁盘缓存：只负责「首屏那一帧」。
///
/// 和 [boardRemoteProvider] 分开，是因为两者节奏差了一个数量级：读缓存是几
/// 毫秒，拉网络是几百毫秒到几秒。合成一个必然有一边要等另一边，分开之后界面
/// 可以先把缓存画出来，网络结果到了再无缝换上去。
final cachedBoardProvider = FutureProvider<DeckBoard?>((ref) async {
  final boardId = ref.watch(currentBoardIdProvider);
  final store = ref.watch(localStoreProvider);
  if (boardId == null) return null;
  final hit = await store?.readBoard(boardId);
  return hit?.board;
});

/// 当前看板的权威状态：网络拉取 + 本地写入。
///
/// 以前这里是 StreamProvider（缓存 yield 一次、网络 yield 一次），换状态只能
/// 靠 invalidate 重建整条流：改一张卡 → 界面瞬间回到 loading（列宽、滚动位置、
/// 正在编辑的输入框全得重来）→ 磁盘整板重读 → 再打一次整板 GET。一次改动付
/// 三份代价，而这份改动其实早就写进本地副本了。
///
/// 现在状态可以直接写：
/// - [applyLocal]：本地改完立刻塞进来，界面只换数据、不重建、不闪；
/// - [adopt]：拿到服务器权威结果（新建卡片、手动同步）时覆盖。
class BoardNotifier extends AsyncNotifier<DeckBoard?> {
  @override
  Future<DeckBoard?> build() async {
    final boardId = ref.watch(currentBoardIdProvider);
    final client = ref.watch(deckClientProvider);
    final store = ref.watch(localStoreProvider);
    final account = ref.watch(activeAccountProvider);
    final sync = ref.read(syncControllerProvider.notifier);
    if (boardId == null) return null;

    // 纯本地空间：不 flush 队列、不发 GET，板详情完全以本机 board_details 为准。
    if (account?.isLocal ?? false) {
      final cached = await store?.readBoard(boardId);
      return cached?.board;
    }

    // 退出保留 / 暂无可用凭证：同样展示磁盘缓存，而不是返回 null 让详情区空白。
    // 队列不在这里 flush（SyncController 对 null client 安全空转），重登后会补推。
    if (client == null) {
      final cached = await store?.readBoard(boardId);
      return cached?.board;
    }

    final cacheSpan = Perf.span('board.cache');
    final cached = await store?.readBoard(boardId);
    cacheSpan.end(note: cached == null ? 'miss' : 'hit');
    if (cached == null) {
      // 缓存里没有这块板：多半是刚被删掉，或者别的客户端删了它。
      // 清单里已经没有这个 id 时，别再去服务器找，直接当作「没有当前看板」。
      final list = await store?.readBoards();
      if (list != null && list.boards.every((b) => b.id != boardId)) {
        return null;
      }
    }

    // 有没发出去的本地改动时，先把它们推上去再拉，否则服务器那份会盖掉本地。
    // 用 flush 回来的结果判断还剩几条，别回头再读一遍队列：那一次读很可能
    // 落在另一趟重放的中间，读到「还没消费完」的假象。
    final queued = await store?.readQueue() ?? const <PendingOp>[];
    if (queued.isNotEmpty) {
      final flushed = await sync.flush();
      if (flushed.leftover) {
        sync.markOffline();
        if (cached != null) return cached.board;
      }
    }

    final fetchSpan = Perf.span('board.fetch');
    try {
      final fresh = await client.fetchBoard(boardId, cached: cached?.board);
      await store?.writeBoard(fresh);
      sync.markOnline();
      fetchSpan.end(
          note: '${fresh.activeStacks.length} 列 / '
              '${fresh.activeStacks.fold<int>(0, (n, s) => n + s.cards.length)} 卡');
      return fresh;
    } on DeckNotModified {
      // 304：手里那份缓存就是最新的。
      sync.markOnline();
      return cached?.board;
    } on DeckOfflineException {
      sync.markOffline();
      if (cached == null) rethrow;
      return cached.board;
    } on DeckException catch (e) {
      if (!e.isServerUnavailable) rethrow;
      sync.markServerDown(e.statusCode!);
      if (cached == null) rethrow;
      return cached.board;
    }
  }

  /// 本地写入后的即时状态：界面保持原样，只换数据。
  void applyLocal(DeckBoard next) => state = AsyncData(next);

  /// 服务器给了权威结果（手动同步、板级设置保存完）时覆盖。
  void adopt(DeckBoard next) => state = AsyncData(next);

  /// 排队里的新建换到了服务端真 id：就地换掉。
  ///
  /// 以前这里是「整板 invalidate」：新建一张卡付 POST + 整板 GET + 清单 GET
  /// 三次请求，界面还整页重建一遍。真答案只是一个 id，换掉就完了。
  /// 新建列时，本列的卡也要跟着指向真列 id。
  void resolveLocalIds(Map<int, int> map) {
    if (map.isEmpty) return;
    final current = state.valueOrNull;
    if (current == null) return;

    var changed = false;
    final stacks = <DeckStack>[];
    for (final stack in current.stacks) {
      final realStackId = map[stack.id];
      var cardsChanged = false;
      final cards = <DeckCard>[];
      for (final card in stack.cards) {
        final realCardId = map[card.id];
        if (realCardId == null) {
          cards.add(card);
          continue;
        }
        cardsChanged = true;
        cards.add(card.copyWith(
          id: realCardId,
          stackId: realStackId ?? card.stackId,
        ));
      }
      if (realStackId == null && !cardsChanged) {
        stacks.add(stack);
        continue;
      }
      changed = true;
      stacks.add(stack.copyWith(
        id: realStackId ?? stack.id,
        cards: cards,
      ));
    }
    if (!changed) return;

    final next = current.copyWith(stacks: stacks);
    state = AsyncData(next);
    // 缓存里也不能留负数 id：下次冷启动会拿它显示，点进去就是 404。
    unawaited(ref.read(localStoreProvider)?.writeBoard(next) ?? Future.value());
  }
}

final boardRemoteProvider =
    AsyncNotifierProvider<BoardNotifier, DeckBoard?>(BoardNotifier.new);

/// 界面与动作层真正读的那个：网络/写入优先，没有就用磁盘缓存垫着。
///
/// 名字仍然是 boardProvider，调用方不用改——它现在是「合并视图」，不再是数据
/// 源本身。要重拉请 invalidate [boardRemoteProvider]。
final boardProvider = Provider<AsyncValue<DeckBoard?>>((ref) {
  final remote = ref.watch(boardRemoteProvider);
  final cached = ref.watch(cachedBoardProvider);
  if (remote.hasValue) return remote;
  // 只有「缓存里真有这块板」才拿来垫：缓存返回 null 的意思是「本地没有」，
  // 那不是数据，是没数据——直接当 AsyncData(null) 会让界面在拉取完成前
  // 先闪一帧「没有看板」的空态。
  final cachedBoard = cached.valueOrNull;
  if (cachedBoard != null) return AsyncData<DeckBoard?>(cachedBoard);
  if (remote.hasError) return remote;
  return const AsyncLoading<DeckBoard?>();
});

/// 排队里还没推上去的本地评论（离线写的），按卡片过滤出来。
Future<List<DeckComment>> _pendingComments(
    LocalStore? store, int cardId) async {
  final ops = await store?.readQueue() ?? const <PendingOp>[];
  final result = <DeckComment>[];
  for (final op in ops) {
    if (op.method != 'POST' || !op.ocs) continue;
    if (op.path != '/cards/$cardId/comments') continue;
    result.add(DeckComment(
      id: op.localId ?? -1,
      cardId: cardId,
      message: (op.body?['message'] ?? '').toString(),
      actorId: '',
      actorDisplayName: DeckStrings.current.me,
      parentId: (op.body?['parentId'] as num?)?.toInt() ?? 0,
      createdAt: op.createdAt,
      pending: true,
    ));
  }
  return result;
}

/// 某张卡片的评论：本地缓存 + 未同步的本地评论先出，再拉服务器。
///
/// autoDispose：评论是随卡片详情打开才需要的，关掉就释放。以前一张卡一条
/// 永活流，翻过的卡越多，内存里挂着的实例越多。
final commentsProvider = StreamProvider.autoDispose
    .family<List<DeckComment>, int>((ref, cardId) async* {
  final client = ref.watch(deckClientProvider);
  final store = ref.watch(localStoreProvider);
  final sync = ref.read(syncControllerProvider.notifier);
  if (client == null) {
    yield const [];
    return;
  }

  final cached = await store?.readComments(cardId);
  final queuedLocally = await _pendingComments(store, cardId);
  final initial = <DeckComment>[...?cached?.comments, ...queuedLocally];
  if (initial.isNotEmpty) yield initial;

  // 有本地评论没推上去就先推一把，否则一会儿拉回来的列表里没有它。
  if (queuedLocally.isNotEmpty) {
    await sync.flush();
  }

  try {
    final fresh = await client.fetchComments(cardId);
    await store?.writeComments(cardId, fresh);
    sync.markOnline();
    final left = await _pendingComments(store, cardId);
    yield [...fresh, ...left];
  } on DeckOfflineException {
    sync.markOffline();
    if (initial.isEmpty) yield const [];
  } on DeckException catch (e) {
    if (!e.isServerUnavailable) rethrow;
    sync.markServerDown(e.statusCode!);
    if (initial.isEmpty) yield const [];
  }
});

/// 一块板里已归档的列。板详情的 `stacks` 不带它们，得单独拉一次。
/// 只在展开「已归档列」时才读，不占首屏。
// 面板关掉就释放，下次展开重拉（本来也是「不占首屏」的一次请求）。
final archivedStacksProvider = FutureProvider.autoDispose
    .family<List<DeckStack>, int>((ref, boardId) async {
  final client = ref.watch(deckClientProvider);
  if (client == null) return const [];
  final sync = ref.read(syncControllerProvider.notifier);
  try {
    final stacks = await client.fetchArchivedStacks(boardId);
    sync.markOnline();
    return stacks;
  } on DeckException catch (e) {
    if (!e.isServerUnavailable) rethrow;
    sync.markServerDown(e.statusCode!);
    return const [];
  }
});

/// 附件区是否显示已删除（软删）的附件。按卡片分开记，切换卡片不串。
final attachmentShowDeletedProvider =
    StateProvider.autoDispose.family<bool, int>((ref, cardId) => false);

/// 卡片附件：直接读服务器，不做本地缓存（附件的真相在服务器上）。
// autoDispose：一张卡一份，卡片详情关掉就释放。以前是永活 family，
// 浏览过的每张卡都会在内存里留一条实例。
final attachmentsProvider = FutureProvider.autoDispose
    .family<List<DeckAttachment>, int>((ref, cardId) async {
  final client = ref.watch(deckClientProvider);
  if (client == null) return const [];
  // watch + select：只关心「这张卡在哪块板的哪一列」。看板还在加载时先别问
  // 服务器（以前拿 boardId=0 发出去，回来是空的、而且 read 不会随看板到达重算），
  // 等它到了这里会自己重算；卡片换列也才会重拉。
  final where = ref.watch(boardProvider.select((value) {
    final board = value.valueOrNull;
    if (board == null) return (0, 0);
    for (final stack in board.stacks) {
      if (stack.cards.any((card) => card.id == cardId)) {
        return (board.id, stack.id);
      }
    }
    return (board.id, 0);
  }));
  final boardId = where.$1;
  if (boardId == 0) return const [];
  final stackId = where.$2;
  try {
    final items = await client.fetchAttachments(
      cardId,
      boardId: boardId,
      stackId: stackId,
    );
    ref.read(syncControllerProvider.notifier).markOnline();
    return items;
  } on DeckOfflineException {
    ref.read(syncControllerProvider.notifier).markOffline();
    rethrow;
  } on DeckException catch (e) {
    if (!e.isServerUnavailable) rethrow;
    ref.read(syncControllerProvider.notifier).markServerDown(e.statusCode!);
    rethrow;
  }
});

/// 看板可指派成员（只读）。
///
/// Deck 没有独立的成员列表路由：`users` / `acl` / `owner` 都内嵌在看板详情
/// 里，由 [DeckBoard.assignableParticipants] 汇总。以前这里单独请求
/// `GET /boards/{id}/users`（更早是 `/participants`），该路由并不存在，
/// 服务器回 405 后候选被永久置空，负责人选择、筛选人名和卡片头像全都拿不到
/// 数据。这里改为纯本地派生，离线缓存里的名单也能正常显示。
final boardParticipantsProvider = FutureProvider.autoDispose
    .family<List<DeckBoardParticipant>, int>((ref, boardId) async {
  final current = ref.watch(boardProvider).valueOrNull;
  if (current != null && current.id == boardId) {
    return current.assignableParticipants;
  }
  // family 也可能被非当前打开的看板调用（如通知跳转预览），退回该板缓存。
  final stored = await ref.watch(localStoreProvider)?.readBoard(boardId);
  return stored?.board.assignableParticipants ?? const [];
});

/// 活动流，按 [limit] 取一份。
///
/// Deck 的活动接口没有 offset/游标，拿不到「更老的一页」，所以翻页的做法是
/// 放大 limit 重取一份（60 → 120 → 180…）。用 family 按 limit 缓存，翻过的那几
/// 页不会因为重建又请求一遍。
final activityProvider =
    FutureProvider.family<List<DeckActivity>, int>((ref, limit) async {
  final client = ref.watch(deckClientProvider);
  if (client == null) return const [];
  try {
    final items = await client.fetchActivity(limit: limit);
    ref.read(syncControllerProvider.notifier).markOnline();
    return items;
  } on DeckOfflineException {
    ref.read(syncControllerProvider.notifier).markOffline();
    rethrow;
  } on DeckException catch (e) {
    if (!e.isServerUnavailable) rethrow;
    ref.read(syncControllerProvider.notifier).markServerDown(e.statusCode!);
    rethrow;
  }
});
