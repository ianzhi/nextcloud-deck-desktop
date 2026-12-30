// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';

class SyncState {
  const SyncState({
    this.offline = false,
    this.serverStatus,
    this.lastSyncedAt,
    this.pending = 0,
    this.flushing = false,
    this.syncing = false,
  });

  final bool offline;

  /// 最近一次读请求收到的 5xx（网关 502、后端 503…）。null 表示服务器正常。
  ///
  /// 和 [offline] 分开：网是通的，只是服务器自己答不上来。这种情况下页面
  /// 一样继续用本地缓存，但提示要写清「服务器不可用」，否则用户会去折腾网络。
  final int? serverStatus;

  bool get serverDown => serverStatus != null;
  final DateTime? lastSyncedAt;
  final int pending;
  final bool flushing;

  /// 手动强制同步正在进行：界面据此转圈，并挡住重复点击。
  final bool syncing;

  bool get needsAttention => offline || serverDown || pending > 0;

  /// 同步条上要显示的那句话；正常时返回 null。
  String? banner(DeckStrings s) {
    if (serverDown) return s.serverUnavailableShowingCache(serverStatus);
    if (offline) return s.offlineShowingCache;
    return null;
  }

  SyncState copyWith({
    bool? offline,
    int? serverStatus,
    bool clearServerStatus = false,
    DateTime? lastSyncedAt,
    int? pending,
    bool? flushing,
    bool? syncing,
  }) =>
      SyncState(
        offline: offline ?? this.offline,
        serverStatus:
            clearServerStatus ? null : (serverStatus ?? this.serverStatus),
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        pending: pending ?? this.pending,
        flushing: flushing ?? this.flushing,
        syncing: syncing ?? this.syncing,
      );
}

/// 一趟重放的结果。
///
/// 调用方拿到它就知道「推上去几条 / 被服务器拒了几条 / 还留在队列里几条」，
/// 不用再回头读一遍队列（那一次读可能读到正在被消费的中间态）。
class FlushResult {
  const FlushResult({
    required this.pushed,
    required this.failed,
    required this.remaining,
    this.created = const {},
  });

  const FlushResult.nothing()
      : pushed = 0,
        failed = 0,
        remaining = 0,
        created = const {};

  /// 推上去（服务器已接受）的条数。
  final int pushed;

  /// 服务器明确拒绝、已经移进「未能同步」列表的条数。
  final int failed;

  /// 还留在队列里的条数：遇到断网或凭证失效就停在这里。
  final int remaining;

  /// 新建类操作换到的真 id：本地临时 id（负数）→ 服务端 id。
  final Map<int, int> created;

  /// 还有没推上去的（不算被拒的）。
  bool get leftover => remaining > 0;
}

class SyncController extends StateNotifier<SyncState> {
  SyncController(this._ref) : super(const SyncState()) {
    unawaited(_loadPending());
    unawaited(_loadLastSync());
  }

  final Ref _ref;

  /// 正在跑的那趟重放。所有调用方共享同一个 Future（见 [flush]）。
  Future<FlushResult>? _inflight;
  bool _syncing = false;
  Timer? _retry;

  LocalStore? get _store => _ref.read(localStoreProvider);
  DeckClient? get _client => _ref.read(deckClientProvider);

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  /// 离线期间每隔一段时间自己试一次，网络一回来就能自动补发。
  void _scheduleRetry() {
    _retry ??= Timer.periodic(const Duration(seconds: 30), (_) async {
      if (!mounted) return;
      if (state.pending == 0) {
        _retry?.cancel();
        _retry = null;
        return;
      }
      await flush();
    });
  }

  Future<void> _loadPending() async {
    final store = _store;
    if (store == null) return;
    final ops = await store.readQueue();
    if (mounted) state = state.copyWith(pending: ops.length);
  }

  /// 最后一次成功同步时间按账号落盘，重启后不用退回「还没同步过」。
  Future<void> _loadLastSync() async {
    final store = _store;
    if (store == null) return;
    final time = await store.readLastSyncAt();
    if (mounted && time != null) {
      state = state.copyWith(lastSyncedAt: time);
    }
  }

  /// 切账号后重新数一下新账号的队列。
  Future<void> reload() async {
    if (!mounted) return;
    state = const SyncState();
    await Future.wait([_loadPending(), _loadLastSync()]);
  }

  void markOnline() {
    if (!state.offline && !state.serverDown) return;
    state = state.copyWith(offline: false, clearServerStatus: true);
  }

  void markOffline() {
    if (!mounted) return;
    if (!state.offline) {
      state = state.copyWith(offline: true, clearServerStatus: true);
    }
    if (state.pending > 0) _scheduleRetry();
  }

  /// 服务器/网关回了 5xx：不是断网，但这次拿不到新数据。
  ///
  /// 不当成离线，否则界面会说「离线」误导用户；也不清排队（网络是通的，
  /// 恢复后立刻能推）。只把状态码挂出来，页面自己决定退回缓存还是报错。
  void markServerDown(int status) {
    if (!mounted) return;
    if (state.serverStatus == status && !state.offline) return;
    state = state.copyWith(offline: false, serverStatus: status);
  }

  /// 这个异常是否只是「服务器暂时答不上来」，读不到新数据就该退回缓存。
  static bool isServerDown(Object e) =>
      e is DeckException && e.isServerUnavailable;

  Future<void> setPending(int count) async {
    if (mounted) state = state.copyWith(pending: count);
  }

  /// 把排队中的写操作按顺序补发。
  ///
  /// 碰到第一条发不出去的就停下（网络还是不通，后面不用试了），
  /// 但把已经成功的丢掉，避免下次重复创建。
  ///
  /// 已经有一趟在跑时返回**那一趟**的结果，而不是直接返回：调用方（看板构建、
  /// 评论流、写路径、手动同步、重试定时器）都要在 flush 之后读队列判断「还剩
  /// 几条」，提前返回会让它们读到正在被消费的那批，误判成离线；两趟并行重放
  /// 同一条 POST，还会把一张卡建成两张。
  Future<FlushResult> flush() {
    final inflight = _inflight;
    if (inflight != null) return inflight;
    final task = _runFlush();
    _inflight = task;
    unawaited(task.whenComplete(() {
      if (identical(_inflight, task)) _inflight = null;
    }));
    return task;
  }

  Future<FlushResult> _runFlush() async {
    final store = _store;
    final client = _client;
    if (store == null || client == null) return const FlushResult.nothing();

    final ops = await store.readQueue();
    if (ops.isEmpty) {
      if (mounted && state.pending != 0) state = state.copyWith(pending: 0);
      return const FlushResult.nothing();
    }
    if (mounted) state = state.copyWith(flushing: true);

    var pushed = 0;
    var failed = 0;
    var offline = false;
    var authStopped = false;
    var newBoard = false;
    final created = <int, int>{};
    for (final op in ops) {
      try {
        final response = await client.replay(op);
        pushed++;
        // 新建类操作：把服务端给的真 id 记下来，交给看板状态就地换掉。
        final localId = op.localId;
        if (localId != null && localId < 0) {
          final id = _createdId(response);
          if (id != null) created[localId] = id;
        }
        if (op.method == 'POST' && op.path == '/boards') newBoard = true;
      } on DeckOfflineException {
        offline = true;
        break;
      } on DeckAuthException {
        // 凭证失效：这条和后面每一条都不可能成功，别把它们记成「冲突」——
        // 等用户重新登录后这些改动仍然有效，原地留在队列里就行。
        authStopped = true;
        DeckLog.instance.warn('sync', 'replay 401 → 队列暂停，等待重新登录');
        break;
      } on DeckException catch (e) {
        // 服务器明确拒绝（版本冲突、卡片已被删……）：这条原地重放不会成功，
        // 所以移出队列、记进「未能同步」列表，由用户决定重推还是丢弃。
        failed++;
        DeckLog.instance
            .warn('sync', 'replay ${op.method} ${op.path} → ${e.message}');
        await _ref.read(conflictsProvider.notifier).record(op, e.message);
      }
    }
    final done = pushed + failed;

    DeckLog.instance.info(
      'sync',
      'replay ${ops.length} op(s) → $pushed ok · $failed rejected · '
          '${ops.length - done} kept${offline ? ' · offline' : ''}',
    );

    final remaining = ops.sublist(done);
    // 断网 / 401 中断时，队首那条是这一趟实际试过但没发出去的，给它记一次
    // 尝试次数，供同步详情展示；后面没轮到的不计数。
    if ((offline || authStopped) && remaining.isNotEmpty) {
      final first = remaining.first;
      remaining[0] = first.copyWith(attempts: first.attempts + 1);
    }
    if (remaining.isEmpty) {
      await store.clearQueue();
    } else {
      await store.writeQueue(remaining);
    }

    if (!mounted) {
      return FlushResult(
        pushed: pushed,
        failed: failed,
        remaining: remaining.length,
        created: created,
      );
    }
    // 断网或凭证失效中断时，这一趟并没有和服务器完成同步，保留上次成功时间，
    // 不把失败的尝试记成「刚刚同步」。
    final reachedServer = !offline && !authStopped;
    final syncedAt = reachedServer ? DateTime.now() : state.lastSyncedAt;
    state = state.copyWith(
      flushing: false,
      pending: remaining.length,
      offline: offline,
      lastSyncedAt: syncedAt,
    );
    if (reachedServer && syncedAt != null) {
      unawaited(store.writeLastSyncAt(syncedAt));
    }
    if (remaining.isEmpty) {
      _retry?.cancel();
      _retry = null;
    } else if (offline) {
      _scheduleRetry();
    }

    // 新建的东西换到了真 id：就地换进当前看板，不重建、不重拉。
    if (created.isNotEmpty) {
      _ref.read(boardRemoteProvider.notifier).resolveLocalIds(created);
    }
    // 只有「新建看板」会多出一整块板，清单得重拉一次；新建列/卡不需要。
    if (newBoard) {
      _ref.invalidate(boardsProvider);
    }
    return FlushResult(
      pushed: pushed,
      failed: failed,
      remaining: remaining.length,
      created: created,
    );
  }

  /// 从 POST 响应里取新建对象的 id。
  ///
  /// Deck 的 POST 都回整份对象（带 id）；OCS 路由包了一层 `ocs.data`，
  /// 老接口有的再包一层 `data`，这里一并剥掉。
  static int? _createdId(dynamic response) {
    var data = response;
    if (data is Map && data['ocs'] is Map) {
      final ocs = data['ocs'] as Map;
      data = ocs['data'] ?? ocs;
    }
    if (data is Map) {
      var item = data;
      if (item['id'] == null && item['data'] is Map) {
        item = item['data'] as Map;
      }
      final id = item['id'];
      if (id is num && id > 0) return id.toInt();
    }
    return null;
  }

  /// 手动强制同步：先补发离线写操作，再把看板清单和当前看板整份从服务器拉一遍。
  ///
  /// 走的是同一个 [DeckClient]（带 Basic 认证与 UA），所以和自动同步没有任何
  /// 数据口径差异；区别只是不看缓存、不看节流，用户点一次就一定打到服务器。
  /// 离线或出错只更新 [SyncState] / 全局横幅，不抛异常给界面。
  Future<void> syncNow() async {
    if (_syncing) return;
    final client = _client;
    if (client == null) return;

    _syncing = true;
    if (mounted) state = state.copyWith(syncing: true);

    try {
      // 顺序不能反：先把本地写操作推上去，再拉，否则刚拉到的数据会被旧操作覆盖。
      await flush();

      final store = _store;
      // 首屏刷新要一次把看板的列和卡片都拿到，否则侧栏有了、点进去还得再等
      // 一轮；`details=true` 就是为这个场景准备的。
      try {
        final boards = await client.fetchBoards(details: true);
        await store?.writeBoards(boards);
      } on DeckNotModified {
        // 清单没变（304），缓存那份继续用。
      }

      final boardId = _ref.read(currentBoardIdProvider);
      if (boardId != null) {
        try {
          final board = await client.fetchBoard(boardId);
          await store?.writeBoard(board);
        } on DeckNotModified {
          // 当前这块板也没变。
        }
      }

      if (!mounted) return;
      final syncedAt = DateTime.now();
      state = state.copyWith(
        syncing: false,
        offline: false,
        lastSyncedAt: syncedAt,
      );
      unawaited(store?.writeLastSyncAt(syncedAt));
      _ref.invalidate(boardsProvider);
      _ref.invalidate(boardRemoteProvider);
    } on DeckOfflineException {
      if (!mounted) return;
      state = state.copyWith(syncing: false, offline: true);
      _scheduleRetry();
    } on DeckAuthException {
      // 横幅已经说明「登录失效」，这里不再叠一条面板错误。
      if (!mounted) return;
      state = state.copyWith(syncing: false);
    } on DeckException catch (e) {
      if (!mounted) return;
      state = state.copyWith(syncing: false);
      _ref.read(panelErrorProvider.notifier).state = e.message;
    } finally {
      _syncing = false;
    }
  }
}
