// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'package:app_kernel/app_kernel.dart';
import 'package:flutter_nc_deck/src/core/board_session.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_reminders.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/login_flow.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/my_day.dart';
import 'package:flutter_nc_deck/src/core/nextcloud_files.dart';
import 'package:flutter_nc_deck/src/core/notification_sync.dart';
import 'package:flutter_nc_deck/src/core/reminders.dart';
import 'package:flutter_nc_deck/src/core/server_notifications.dart';
import 'package:flutter_nc_deck/src/core/system_shell.dart';
import 'package:flutter_nc_deck/src/core/unread_comments.dart';
import 'package:flutter_nc_deck/src/di/deck_kernel.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';
import 'package:flutter_nc_deck/src/state/notification_inbox_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 应用内核：服务容器 + 服务提供者。
///
/// 默认场景（测试、直接起界面）用它自己的内核；`main()` 会先用
/// `overrideWithValue` 换成一个已经 boot 过的内核。
final appKernelProvider = Provider<AppKernel>((ref) {
  final kernel = createDeckKernel();
  ref.onDispose(kernel.dispose);
  return kernel;
});

final configStoreProvider =
    Provider<ConfigStore>((ref) => ref.watch(appKernelProvider).services.get());

/// 所有账号 + 当前账号。空列表 = 没登录过。
final settingsProvider = FutureProvider<DeckSettings>(
    (ref) => ref.watch(configStoreProvider).load());

/// 当前账号；切换账号只改这一个状态，下游 client / 看板全部跟着重建。
final activeAccountProvider = Provider<DeckAccount?>(
  (ref) => ref.watch(settingsProvider).valueOrNull?.active,
);

/// 客户端由内核负责缓存：只有地址/账号/密码变了才换实例。
///
/// 换看板、改显示名、写 lastBoardId 都会产生新的 [DeckAccount] 对象；
/// 如果每次都 new 一个客户端，下游的看板流会被整体重建，界面就会闪。
/// 服务端版本：只在「关于」页用。capabilities 是一次轻量 OCS 请求，
/// 一个会话内缓存住（除非换了账号/地址）。
final serverVersionsProvider = FutureProvider<ServerVersions?>((ref) async {
  final client = ref.watch(deckClientProvider);
  if (client == null) return null;
  return client.fetchServerVersions();
});

final deckClientProvider = Provider<DeckClient?>((ref) {
  final account = ref.watch(activeAccountProvider);
  if (account == null || !account.hasCredentials) return null;
  final client = ref
      .watch(appKernelProvider)
      .services
      .get<DeckClientFactory>()
      .clientFor(account);
  // ETag 台账落到本地库（按账号分库），下次启动还能拿它换 304。
  final store = ref.watch(localStoreProvider);
  if (store != null) {
    client.etags.attach(
      load: store.readEtag,
      save: (key, etag) => store.writeEtag(key, etag),
    );
  }
  return client;
});

/// 网盘（Nextcloud Files）浏览：只用于「从网盘选附件」，读不到就报错给用户看。
final filesBrowserProvider = Provider<NextcloudFiles?>((ref) {
  final account = ref.watch(activeAccountProvider);
  if (account == null || !account.hasCredentials) return null;
  return ref
      .watch(appKernelProvider)
      .services
      .get<NextcloudFilesFactory>()
      .forAccount(account);
});

/// 当前账号的本地副本（看板缓存 + 离线队列）。切账号自动换目录。
/// 用户点了到期提醒、还没被界面消费的跳转目标。
final notificationTapProvider =
    StateProvider<NotificationTarget?>((ref) => null);

/// 系统通知调度器。浏览器/Windows 等没有实现的平台是 null。
final reminderSchedulerProvider = Provider<ReminderScheduler?>((ref) {
  final scheduler = createReminderScheduler(
    onTap: (target) =>
        ref.read(notificationTapProvider.notifier).state = target,
  );
  return scheduler;
});

/// 把缓存里有到期日的卡片排成系统通知。
///
/// 触发点很朴素：看板清单变一次（启动、刷新、同步完）就整体重排一次，
/// 新旧提醒全量替换，所以不会出现删了卡片还在响、或者同一张卡排两条。
class DueReminderService {
  DueReminderService(this._ref);

  final Ref _ref;
  Timer? _debounce;
  bool _running = false;
  bool _dirty = false;
  bool _askedPermission = false;

  ReminderScheduler? get _scheduler => _ref.read(reminderSchedulerProvider);

  /// 攒一下再排：启动时缓存和网络会连着触发两三次。
  void scheduleSync({Duration delay = const Duration(seconds: 3)}) {
    // 没实现通知的平台（测试、Web、Windows）连定时器都别留。
    if (_scheduler == null) return;
    _debounce?.cancel();
    _debounce = Timer(delay, () => unawaited(sync()));
  }

  Future<void> sync({bool askPermission = false}) async {
    if (_running) {
      _dirty = true;
      return;
    }
    _running = true;
    try {
      await _syncOnce(askPermission: askPermission);
    } catch (_) {
      // 通知只是锦上添花：插件不可用（测试、Web、权限异常）时绝不能让
      // 同步流程跟着挂掉。
    } finally {
      _running = false;
      if (_dirty) {
        _dirty = false;
        unawaited(sync(askPermission: askPermission));
      }
    }
  }

  Future<void> _syncOnce({required bool askPermission}) async {
    final scheduler = _scheduler;
    if (scheduler == null) return;

    final settings = await _ref.read(settingsProvider.future);
    final store = _ref.read(localStoreProvider);
    if (!settings.dueReminders || store == null) {
      await scheduler.cancelAll();
      return;
    }

    // Android 13+ 的通知权限是运行时权限：不主动问，系统会静默把通知丢掉，
    // 用户只会觉得「到期了根本没提醒」。只在第一次排期时问一遍。
    if (!_askedPermission) {
      _askedPermission = true;
      if (!await scheduler.requestPermission()) {
        await scheduler.cancelAll();
        return;
      }
    }

    final boards = <DeckBoard>[];
    final cached = await store.readBoards();
    for (final entry in cached?.boards ?? const <DeckBoard>[]) {
      final board = await store.readBoard(entry.id);
      if (board != null) boards.add(board.board);
    }

    final strings = DeckStrings.current;
    final reminders = collectDueReminders(
      boards,
      now: DateTime.now(),
      bodyOf: (board, stack) =>
          strings.dueReminderBody(board.title, stack.title),
    );
    if (reminders.isEmpty) {
      await scheduler.cancelAll();
      return;
    }
    if (askPermission && !await scheduler.requestPermission()) {
      // 拒绝了就什么都别排，免得每次启动都白跑一趟。
      return;
    }
    await scheduler.replaceAll(reminders);
  }

  void dispose() => _debounce?.cancel();
}

final dueReminderServiceProvider = Provider<DueReminderService>((ref) {
  final service = DueReminderService(ref);
  ref.onDispose(service.dispose);
  return service;
});

/// 已弹过的服务端通知 id：按「服务器 + 账号」分开存，切账号不会互相串。
///
/// 存在 SharedPreferences 里而不是配置里：它是一次性的去重账本，丢了最多
/// 重弹一次，不值得进配置结构、更不该跟着配置一起被导出。
class PrefsSeenStore implements NotificationSeenStore {
  PrefsSeenStore(this.key);

  final String key;

  @override
  Future<Set<int>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(key) ?? const <String>[];
    return {
      for (final item in raw)
        if (int.tryParse(item) != null) int.parse(item),
    };
  }

  @override
  Future<void> save(Set<int> ids) async {
    final prefs = await SharedPreferences.getInstance();
    final sorted = ids.toList()..sort();
    await prefs.setStringList(key, sorted.map((e) => '$e').toList());
  }
}

/// 服务端通知（Nextcloud notifications）→ 系统通知。
///
/// 长连接优先、轮询兜底；开关在「我的 → 外观」里。
class ServerNotificationService {
  ServerNotificationService(this._ref);

  final Ref _ref;
  NotificationSync? _sync;
  String? _key;

  bool get live => _sync?.live ?? false;

  /// 按当前账号重建。重复调用是安全的：配置没变就直接返回。
  Future<void> restart() async {
    final account = _ref.read(activeAccountProvider);
    final settings = await _ref.read(settingsProvider.future);
    final client = _ref.read(deckClientProvider);
    final scheduler = _ref.read(reminderSchedulerProvider);

    // 通知列表按账号存；开关关了只是不同步新的，旧的那份照样能翻。
    final inboxKey = account == null ? null : '${account.baseUrl}|${account.username}';
    unawaited(
        _ref.read(notificationInboxProvider.notifier).useAccount(inboxKey));

    final key = (account == null || client == null || !settings.serverNotifications)
        ? null
        : inboxKey;
    if (key == _key) return;

    await _sync?.stop();
    _sync = null;
    _key = key;
    if (key == null || scheduler == null) return;

    if (!await scheduler.requestPermission()) {
      // 用户不给通知权限，就别开长连接白耗电。
      return;
    }

    final sync = NotificationSync(
      client: client!,
      seenStore: PrefsSeenStore('notifications.seen.$key'),
      onNew: (fresh) => _dispatch(fresh, scheduler),
      // 列表要的是完整一屏（含历史），系统通知只要新的那些。
      onFeed: (items, {required firstSync}) => unawaited(
        _ref
            .read(notificationInboxProvider.notifier)
            .mergeFeed(items, markRead: firstSync),
      ),
    );
    _sync = sync;
    await sync.start();
  }

  Future<void> _dispatch(
      List<ServerNotification> fresh, ReminderScheduler scheduler) async {
    for (final n in fresh) {
      // 卡片链接解析出来才带跳转目标：点开就是那张卡，不用用户自己找。
      final target = cardLinkTarget(n.link);
      await scheduler.showNow(
        // 通知 id 是服务器全局自增的小整数，和到期提醒用的卡片 id 不在一个
        // 量级；取负数再加一层保险，两边永远不会互相覆盖。
        id: -n.id,
        title: notificationTitleOf(n),
        body: notificationBodyOf(n),
        boardId: target?.$1,
        cardId: target?.$2,
      );
    }
  }

  /// 用户手动刷新、或刚切完账号：立刻补拉一次。
  Future<void> refreshNow() async => _sync?.poll();

  Future<void> dispose() async => _sync?.stop();
}

final serverNotificationServiceProvider =
    Provider<ServerNotificationService>((ref) {
  final service = ServerNotificationService(ref);
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// 「我的一天」的数据：跨看板，所以不能只读当前看板。
///
/// 优先问服务器（每块看板一次详情请求，看板数量本来就不多），失败或没登录
/// 就退回本地缓存——这条视图宁可显示上次的数据，也不要白屏。
final myDayBoardsProvider = FutureProvider<List<DeckBoard>>((ref) async {
  final store = ref.watch(localStoreProvider);
  final client = ref.watch(deckClientProvider);

  Future<List<DeckBoard>> fromCache() async {
    if (store == null) return const [];
    final cached = await store.readBoards();
    final result = <DeckBoard>[];
    for (final entry in cached?.boards ?? const <DeckBoard>[]) {
      if (entry.archived) continue;
      final detail = await store.readBoard(entry.id);
      if (detail != null) result.add(detail.board);
    }
    return result;
  }

  if (client == null) return fromCache();

  try {
    // 304 说明清单没变：拿缓存里的那份当清单，别整页回退。
    List<DeckBoard> boards;
    try {
      boards = await client.fetchBoards();
    } on DeckNotModified {
      final cached = await store?.readBoards();
      if (cached == null || cached.boards.isEmpty) return await fromCache();
      boards = cached.boards;
    }
    final active = boards.where((b) => !b.archived).toList();
    final details = await Future.wait(active.map((board) async {
      try {
        return await client.fetchBoard(board.id);
      } catch (_) {
        return null;
      }
    }));
    final loaded = details.whereType<DeckBoard>().toList();
    if (loaded.isNotEmpty) return loaded;
    return await fromCache();
  } catch (_) {
    return fromCache();
  }
});

/// 侧栏角标：只读本地缓存算"今天要处理几条"。
///
/// 角标要是也走 [myDayBoardsProvider]，冷启动就得为它把每块看板拉一遍；
/// 缓存本来就是上次同步的结果，拿来当个提示绰绰有余，进页面再拉新的。
final myDayBadgeProvider = FutureProvider<int>((ref) async {
  final store = ref.watch(localStoreProvider);
  final account = ref.watch(activeAccountProvider);
  if (store == null || account == null) return 0;
  final cached = await store.readBoards();
  final boards = <DeckBoard>[];
  for (final entry in cached?.boards ?? const <DeckBoard>[]) {
    if (entry.archived) continue;
    final detail = await store.readBoard(entry.id);
    if (detail != null) boards.add(detail.board);
  }
  return collectMyDay(
    boards,
    uid: account.username,
    now: DateTime.now(),
  ).todayCount;
});

/// 「我的一天」页面是否已经打开过。没打开过就不挂它，省掉启动时的跨看板拉取。
final myDayMountedProvider = StateProvider<bool>((ref) => false);

/// 通知页有没有被打开过：没打开就不挂那一页，窄屏上免得两页的标题栏叠在一起。
final notificationsMountedProvider = StateProvider<bool>((ref) => false);

/// 回收站页有没有被打开过：和通知一样，没打开就不挂，省掉一次多余的拉取。
final boardTrashMountedProvider = StateProvider<bool>((ref) => false);

/// 有未读评论的卡（按未读条数排序）。和「我的一天」一样读本地缓存，
/// 每块板的详情都要过一遍，所以只在打开「未读评论」时才取。
final unreadCommentsProvider =
    FutureProvider<List<UnreadCommentHit>>((ref) async {
  final store = ref.watch(localStoreProvider);
  if (store == null) return const [];
  final cached = await store.readBoards();
  final boards = <DeckBoard>[];
  for (final entry in cached?.boards ?? const <DeckBoard>[]) {
    if (entry.archived) continue;
    final detail = await store.readBoard(entry.id);
    if (detail != null) boards.add(detail.board);
  }
  return collectUnreadComments(boards);
});

/// 「我的一天」的分组结果。日期从 [now] 算，避免跨零点后分组不刷新。
final myDayProvider = FutureProvider<MyDay>((ref) async {
  final boards = await ref.watch(myDayBoardsProvider.future);
  final account = ref.watch(activeAccountProvider);
  return collectMyDay(
    boards,
    uid: account?.username ?? '',
    now: DateTime.now(),
  );
});

final localStoreProvider = Provider<LocalStore?>((ref) {
  final account = ref.watch(activeAccountProvider);
  if (account == null) return null;
  return ref
      .watch(appKernelProvider)
      .services
      .get<LocalStoreFactory>()
      .forAccount(account.id);
});

/// 同步状态：离线与否、上次同步时间、还有几条写操作没发出去。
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

class SyncController extends StateNotifier<SyncState> {
  SyncController(this._ref) : super(const SyncState()) {
    unawaited(_loadPending());
  }

  final Ref _ref;
  bool _flushing = false;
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

  /// 切账号后重新数一下新账号的队列。
  Future<void> reload() async {
    if (!mounted) return;
    state = const SyncState();
    await _loadPending();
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
  Future<void> flush() async {
    if (_flushing) return;
    final store = _store;
    final client = _client;
    if (store == null || client == null) return;
    final ops = await store.readQueue();
    if (ops.isEmpty) {
      if (state.pending != 0) state = state.copyWith(pending: 0);
      return;
    }
    _flushing = true;
    if (mounted) state = state.copyWith(flushing: true);

    var done = 0;
    var offline = false;
    for (final op in ops) {
      try {
        await client.replay(op);
        done++;
      } on DeckOfflineException {
        offline = true;
        break;
      } on DeckException catch (e) {
        // 服务器明确拒绝（版本冲突、卡片已被删……）：这条原地重放不会成功，
        // 所以从现在起只留在「未能同步」列表里，由用户决定重推还是丢弃。
        done++;
        await _ref.read(conflictsProvider.notifier).record(op, e.message);
      }
    }

    final remaining = ops.sublist(done);
    if (remaining.isEmpty) {
      await store.clearQueue();
    } else {
      await store.writeQueue(remaining);
    }

    _flushing = false;
    if (!mounted) return;
    state = state.copyWith(
      flushing: false,
      pending: remaining.length,
      offline: offline,
      lastSyncedAt: offline ? state.lastSyncedAt : DateTime.now(),
    );
    if (remaining.isEmpty) {
      _retry?.cancel();
      _retry = null;
    } else if (offline) {
      _scheduleRetry();
    }
    if (done > 0) {
      _ref.invalidate(boardsProvider);
      _ref.invalidate(boardProvider);
    }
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
      state = state.copyWith(
        syncing: false,
        offline: false,
        lastSyncedAt: DateTime.now(),
      );
      _ref.invalidate(boardsProvider);
      _ref.invalidate(boardProvider);
    } on DeckOfflineException {
      if (!mounted) return;
      state = state.copyWith(syncing: false, offline: true);
      _scheduleRetry();
    } on DeckException catch (e) {
      if (!mounted) return;
      state = state.copyWith(syncing: false);
      _ref.read(panelErrorProvider.notifier).state = e.message;
    } finally {
      _syncing = false;
    }
  }
}

final syncControllerProvider = StateNotifierProvider<SyncController, SyncState>(
    (ref) => SyncController(ref));

/// 全局横幅提示（连接失败、冲突等）。
final panelErrorProvider = StateProvider<String?>((ref) => null);

/// 本地数据在启动时留下的提示（迁移警告、数据版本比应用新等）。
/// 由 main 在跑完迁移后写入，用户关掉就不再出现。
final dataNoticeProvider = StateProvider<String?>((ref) => null);

/// 请求打开搜索面板：托盘菜单没有 BuildContext，只能往这里放一个自增令牌，
/// 界面侧监听到变化就弹面板。
/// 批量操作模式：非空表示正在多选，集合里是卡片 id。
/// 放在 provider 里而不是页面 state，切到别的标签再回来选中状态还在。
final selectedCardsProvider = StateProvider<Set<int>>((ref) => const {});

final searchRequestProvider = StateProvider<int>((ref) => 0);

/// 请求打开「快速新建卡片」：托盘菜单同样拿不到 BuildContext。
final quickAddRequestProvider = StateProvider<int>((ref) => 0);

/// 账号切换菜单里点「添加账号…」时置 true，账号页看到后直接把登录表单展开。
final addAccountRequestProvider = StateProvider<bool>((ref) => false);

/// 右侧面板显示什么：看板、「我的一天」、通知、回收站、设置，
/// 以及从设置「关于」里进去的许可协议与第三方组件两个二级面板。
enum PanelView { board, myDay, notifications, trash, settings, licenses, thirdParty, donate }

final panelViewProvider = StateProvider<PanelView>((ref) => PanelView.board);

/// 窄屏（手机）下左侧看板列表是抽屉：点汉堡按钮打开，选完看板自动收起。
/// 宽屏上这个值不起作用，侧栏一直显示。
final sidebarDrawerProvider = StateProvider<bool>((ref) => false);

/// 看板的两种看法：列视图（原来的看板）与到期视图（按时限归组）。
enum BoardViewMode { columns, due, timeline }

final boardViewModeProvider =
    StateProvider<BoardViewMode>((ref) => BoardViewMode.columns);

/// 卡片筛选条件。同一类里多选是「或」，不同类型之间是「且」：
/// 选了标签 A、B 和负责人 U，命中条件是 (A 或 B) 且 (U)。
/// 到期这一维的筛法。单选才符合「我只看逾期的」这种心态，
/// 多选会互相吞掉（逾期 + 本周内 = 本周内）。
enum DueFilter { any, overdue, today, thisWeek, none }

/// 看板筛选条件。
///
/// 语义按人的直觉定：**同一组内是「或」，跨组是「且」**。
/// - 勾了两个标签 = 「这些标签里任意一个的卡」（Trello 也是这么做的）；
///   想要「同时有这两个标签」不是用户的常见想法，做了反而要教。
/// - 指派给同样：我 / 未指派 / 其他人，任一命中即可。
/// - 到期、隐藏已完成、只看未读是开关式条件，与上面几组是「且」。
///
/// 筛选是**临时的视野**，不落盘、不按看板记忆：切走再回来就清空。
/// 记住筛选会让用户下次打开看板时以为卡片丢了。
class CardFilters {
  const CardFilters({
    this.labels = const {},
    this.assignees = const {},
    this.due = DueFilter.any,
    this.hideCompleted = false,
    this.unreadOnly = false,
  });

  final Set<int> labels;
  final Set<String> assignees;
  final DueFilter due;
  final bool hideCompleted;
  final bool unreadOnly;

  bool get isEmpty =>
      labels.isEmpty &&
      assignees.isEmpty &&
      due == DueFilter.any &&
      !hideCompleted &&
      !unreadOnly;

  /// 「几项条件」——头部漏斗按钮上的数字。同一组多选只算一项，
  /// 因为徽标要回答的是「我有几处被筛掉了」，不是勾了几个框。
  int get activeCount =>
      (labels.isEmpty ? 0 : 1) +
      (assignees.isEmpty ? 0 : 1) +
      (due == DueFilter.any ? 0 : 1) +
      (hideCompleted ? 1 : 0) +
      (unreadOnly ? 1 : 0);

  CardFilters copyWith({
    Set<int>? labels,
    Set<String>? assignees,
    DueFilter? due,
    bool? hideCompleted,
    bool? unreadOnly,
  }) =>
      CardFilters(
        labels: labels ?? this.labels,
        assignees: assignees ?? this.assignees,
        due: due ?? this.due,
        hideCompleted: hideCompleted ?? this.hideCompleted,
        unreadOnly: unreadOnly ?? this.unreadOnly,
      );

  /// [now] 由调用方传当天的零点，跨零点后重算才不会错。
  /// [unreadCardIds] 只有在开了「只看未读」时才有值，其余时候是空集合。
  /// 卡片是否命中这组条件。
  ///
  /// `now` 不传就按本机今天算：到期类的条件只需要「今天是哪天」，
  /// 让它必填只能在每个调用点重复算一遍日期（测试里还容易漏）。
  bool matches(
    DeckCard card, {
    DateTime? now,
    Set<int> unreadCardIds = const {},
  }) {
    final today = _dayOf(now ?? DateTime.now());
    if (labels.isNotEmpty && !card.labels.any((l) => labels.contains(l.id))) {
      return false;
    }
    if (assignees.isNotEmpty && !card.assignedUsers.any(assignees.contains)) {
      return false;
    }
    if (hideCompleted && card.done != null) return false;
    if (unreadOnly && !unreadCardIds.contains(card.id)) return false;
    switch (due) {
      case DueFilter.any:
        break;
      case DueFilter.none:
        if (card.dueDate != null) return false;
      case DueFilter.overdue:
        final d = card.dueDate;
        if (d == null || !_dayOf(d).isBefore(today)) return false;
      case DueFilter.today:
        final d = card.dueDate;
        if (d == null || _dayOf(d) != today) return false;
      case DueFilter.thisWeek:
        final d = card.dueDate;
        if (d == null) return false;
        final day = _dayOf(d);
        // 「本周内」= 今天到本周末（含今天），逾期的卡不混进来。
        if (day.isBefore(today)) return false;
        if (day.isAfter(today.add(const Duration(days: 7)))) return false;
    }
    return true;
  }

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  /// 包成 `bool Function(DeckCard)`，方便传给 `where` / `buildTimeline(keep:)`。
  bool Function(DeckCard) matcher({
    DateTime? now,
    Set<int> unreadCardIds = const {},
  }) {
    final day = now == null ? _dayOf(DateTime.now()) : _dayOf(now);
    return (card) =>
        matches(card, now: day, unreadCardIds: unreadCardIds);
  }

  CardFilters toggleLabel(int id) => copyWith(
        labels: labels.contains(id)
            ? (Set.of(labels)..remove(id))
            : (Set.of(labels)..add(id)),
      );

  CardFilters toggleAssignee(String uid) => copyWith(
        assignees: assignees.contains(uid)
            ? (Set.of(assignees)..remove(uid))
            : (Set.of(assignees)..add(uid)),
      );
}

final cardFiltersProvider =
    StateProvider<CardFilters>((ref) => const CardFilters());

/// 负责人 uid → 显示名。只在用户点开负责人选择时填一次，
/// 免得筛选条为了显示名字常驻一个成员请求。
final personNamesProvider =
    StateProvider<Map<String, String>>((ref) => const {});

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
    yield const [];
    return;
  }

  final cached = await store?.readBoards();
  if (cached != null && cached.boards.isNotEmpty) {
    yield cached.boards;
  }

  try {
    final fresh = await client.fetchBoards();
    await store?.writeBoards(fresh);
    sync.markOnline();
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

/// 当前看板详情（带列与卡片）。同样是「缓存先出、网络后到」。
/// 一块板的设置（`notify-due` / `calendar` / …）。
///
/// 板详情里不一定带 `settings` 段，所以单独去 config 路由拿；拿不到就返回
/// null，界面退回板详情里那份（老服务端可能整段没有）。离线读失败不当错误，
/// 设置页没必要因为断网整片报红。
final boardConfigProvider =
    FutureProvider.family<DeckBoardSettings?, int>((ref, boardId) async {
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

final boardProvider = StreamProvider<DeckBoard?>((ref) async* {
  final boardId = ref.watch(currentBoardIdProvider);
  final client = ref.watch(deckClientProvider);
  final store = ref.watch(localStoreProvider);
  final sync = ref.read(syncControllerProvider.notifier);
  if (client == null || boardId == null) {
    yield null;
    return;
  }

  final cached = await store?.readBoard(boardId);
  if (cached != null) {
    yield cached.board;
  } else {
    // 缓存里没有这块板：多半是刚被删掉，或者别的客户端删了它。
    // 清单里已经没有这个 id 时，别再去服务器找，直接当作「没有当前看板」。
    final list = await store?.readBoards();
    if (list != null && list.boards.every((b) => b.id != boardId)) {
      yield null;
      return;
    }
  }

  // 有没发出去的本地改动时，先把它们推上去再拉，否则服务器那份会盖掉本地。
  final queued = await store?.readQueue() ?? const <PendingOp>[];
  if (queued.isNotEmpty) {
    await sync.flush();
    final left = await store?.readQueue() ?? const <PendingOp>[];
    if (left.isNotEmpty) {
      sync.markOffline();
      if (cached != null) return;
    }
  }

  try {
    final fresh = await client.fetchBoard(boardId);
    await store?.writeBoard(fresh);
    sync.markOnline();
    yield fresh;
  } on DeckNotModified {
    // 304：刚 yield 的缓存就是最新的。
    sync.markOnline();
  } on DeckOfflineException {
    sync.markOffline();
    if (cached == null) rethrow;
  } on DeckException catch (e) {
    if (!e.isServerUnavailable) rethrow;
    sync.markServerDown(e.statusCode!);
    if (cached == null) rethrow;
  }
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
final commentsProvider =
    StreamProvider.family<List<DeckComment>, int>((ref, cardId) async* {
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

/// Deck 活动流（只读，来自 Nextcloud 活动应用）。离线时只能报错，本地不存。
/// 一块板里已归档的列。板详情的 `stacks` 不带它们，得单独拉一次。
/// 只在展开「已归档列」时才读，不占首屏。
final archivedStacksProvider =
    FutureProvider.family<List<DeckStack>, int>((ref, boardId) async {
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
    StateProvider.family<bool, int>((ref, cardId) => false);

/// 卡片附件：直接读服务器，不做本地缓存（附件的真相在服务器上）。
final attachmentsProvider =
    FutureProvider.family<List<DeckAttachment>, int>((ref, cardId) async {
  final client = ref.watch(deckClientProvider);
  if (client == null) return const [];
  final board = ref.read(boardProvider).valueOrNull;
  var stackId = 0;
  if (board != null) {
    for (final stack in board.stacks) {
      if (stack.cards.any((c) => c.id == cardId)) {
        stackId = stack.id;
        break;
      }
    }
  }
  try {
    final items = await client.fetchAttachments(
      cardId,
      boardId: board?.id ?? 0,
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

/// 看板成员（只读，服务器为准）。离线时退回空列表：负责人只能改在线，
/// 显示上宁可少一行，也不要拿过期名单去指派。
final boardParticipantsProvider =
    FutureProvider.family<List<DeckBoardParticipant>, int>(
        (ref, boardId) async {
  final client = ref.watch(deckClientProvider);
  if (client == null) return const [];
  try {
    final items = await client.fetchParticipants(boardId);
    ref.read(syncControllerProvider.notifier).markOnline();
    return items;
  } on DeckException {
    return const [];
  }
});

final activityProvider = FutureProvider<List<DeckActivity>>((ref) async {
  final client = ref.watch(deckClientProvider);
  if (client == null) return const [];
  try {
    final items = await client.fetchActivity(limit: 60);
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

/// 账号层面的操作：添加、切换、删除、补显示名。
class AccountActions {
  AccountActions(this._ref);

  final Ref _ref;

  Future<DeckSettings> _load() => _ref.read(configStoreProvider).load();

  static DeckAccount? _find(List<DeckAccount> accounts, String id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<void> _save(DeckSettings settings) async {
    await _ref.read(configStoreProvider).save(settings);
    _ref.invalidate(settingsProvider);
    await _ref.read(settingsProvider.future);
  }

  /// 登录成功（Login Flow 或手动填）后落库。同服务器同用户则覆盖旧凭证。
  Future<DeckAccount> addAccount({
    required String baseUrl,
    required String username,
    required String appPassword,
    String? displayName,
  }) async {
    final account = DeckAccount(
      id: DeckAccount.makeId(baseUrl, username),
      baseUrl: baseUrl,
      username: username,
      appPassword: appPassword,
      displayName: displayName,
    );
    final settings = await _load();
    await _save(settings.withAccount(account, activate: true));
    _resetBoardSelection();
    // 显示名取不到也无所谓，别挡住登录。
    unawaited(_refreshDisplayName(account.id));
    return account;
  }

  /// 从 Login Flow 的结果直接建账号。
  Future<DeckAccount> addFromLogin(LoginFlowCredentials creds) => addAccount(
        baseUrl: DeckClient.normalizeBaseUrl(creds.serverUrl),
        username: creds.loginName,
        appPassword: creds.appPassword,
      );

  Future<void> switchAccount(String accountId) async {
    final settings = await _load();
    if (settings.active?.id == accountId) return;
    await _save(settings.copyWith(activeAccountId: accountId));
    _ref.read(panelViewProvider.notifier).state = PanelView.board;
    _ref.read(panelErrorProvider.notifier).state = null;
    _resetBoardSelection();
    unawaited(_ref.read(syncControllerProvider.notifier).reload());
  }

  Future<void> removeAccount(String accountId) async {
    final settings = await _load();
    await _save(settings.withoutAccount(accountId));
    // 账号已从配置里摘掉；再把本地缓存副本清掉，磁盘上不留它的东西。
    final stores =
        _ref.read(appKernelProvider).services.get<LocalStoreFactory>();
    unawaited(stores.forAccount(accountId).wipe());
    stores.forget(accountId);
    _resetBoardSelection();
    unawaited(_ref.read(syncControllerProvider.notifier).reload());
    if (!(await _load()).hasAccounts) {
      _ref.read(panelViewProvider.notifier).state = PanelView.settings;
    }
  }

  /// 账号密码变了（重新登录同一账号）时覆盖。
  Future<void> updateCredentials(
    String accountId, {
    required String baseUrl,
    required String username,
    required String appPassword,
  }) async {
    final settings = await _load();
    final old = _find(settings.accounts, accountId);
    if (old == null) {
      await addAccount(
          baseUrl: baseUrl, username: username, appPassword: appPassword);
      return;
    }
    await _save(settings.withAccount(old.copyWith(
      baseUrl: baseUrl,
      username: username,
      appPassword: appPassword,
    )));
  }

  Future<void> renameDisplayName(String accountId, String displayName) async {
    final settings = await _load();
    final old = _find(settings.accounts, accountId);
    if (old == null) return;
    await _save(settings.withAccount(old.copyWith(displayName: displayName)));
  }

  /// 外观偏好（跟随系统 / 亮色 / 暗色）。全局生效，跟账号无关。
  Future<void> setThemeMode(DeckThemeMode mode) async {
    final settings = await _load();
    if (settings.themeMode == mode) return;
    await _save(settings.copyWith(themeMode: mode));
  }

  /// 语言偏好（跟随系统 / 英语 / 中文）。全局生效，跟账号无关。
  Future<void> setLanguage(DeckLanguage language) async {
    final settings = await _load();
    if (settings.language == language) return;
    await _save(settings.copyWith(language: language));
  }

  /// 文字大小（跟随系统 / 小 / 标准 / 大 / 特大）。全局生效。
  Future<void> setTextSize(DeckTextSize size) async {
    final settings = await _load();
    if (settings.textSize == size) return;
    await _save(settings.copyWith(textSize: size));
  }

  /// 强调色（主题色）。和亮暗一样是全局偏好，切换后整棵树重建。
  Future<void> setAccent(DeckAccent accent) async {
    final settings = await _load();
    if (settings.accent == accent) return;
    await _save(settings.copyWith(accent: accent));
  }

  /// 到期提醒开关。打开时顺便申请通知权限并立刻重排一次。
  Future<bool> setDueReminders(bool enabled) async {
    final settings = await _load();
    if (settings.dueReminders == enabled) return true;
    await _save(settings.copyWith(dueReminders: enabled));
    final scheduler = _ref.read(reminderSchedulerProvider);
    if (!enabled) {
      await scheduler?.cancelAll();
      return true;
    }
    final granted = await scheduler?.requestPermission() ?? false;
    if (!granted) {
      await _save(settings.copyWith(dueReminders: false));
      return false;
    }
    await _ref.read(dueReminderServiceProvider).sync();
    return true;
  }

  /// 服务器通知开关。打开时申请权限并立刻起一次同步；拒绝就回滚成关。
  Future<bool> setServerNotifications(bool enabled) async {
    final settings = await _load();
    if (settings.serverNotifications == enabled) return true;
    await _save(settings.copyWith(serverNotifications: enabled));
    final scheduler = _ref.read(reminderSchedulerProvider);
    if (enabled) {
      final granted = await scheduler?.requestPermission() ?? false;
      if (!granted) {
        await _save(settings.copyWith(serverNotifications: false));
        return false;
      }
    }
    await _ref.read(serverNotificationServiceProvider).restart();
    return true;
  }

  /// 应用内未读提示的样式：数字角标 / 红点 / 不提示。
  Future<void> setBadgeStyle(DeckBadgeStyle style) async {
    final settings = await _load();
    if (settings.badgeStyle == style) return;
    await _save(settings.copyWith(badgeStyle: style));
  }

  /// 系统图标角标开关。关掉立刻把角标清掉，别让 Dock 上留个旧数字。
  /// 列表页内容宽度：定宽 / 全宽。纯窗口偏好，不触发同步。
  Future<void> setContentWidth(DeckContentWidth width) async {
    final settings = await _load();
    if (settings.contentWidth == width) return;
    await _save(settings.copyWith(contentWidth: width));
  }

  /// 桌面侧栏收起/展开。纯窗口偏好，不触发同步、不影响账号。
  Future<void> setSidebarCollapsed(bool collapsed) async {
    final settings = await _load();
    if (settings.sidebarCollapsed == collapsed) return;
    await _save(settings.copyWith(sidebarCollapsed: collapsed));
  }

  Future<void> setAppIconBadge(bool enabled) async {
    final settings = await _load();
    if (settings.appIconBadge == enabled) return;
    await _save(settings.copyWith(appIconBadge: enabled));
    if (!enabled) await SystemShell.instance.setAppIconBadge(0);
  }

  /// 记下这个账号最后看的看板，下次切换回来直接回到同一块。
  Future<void> rememberBoard(String accountId, int? boardId) async {
    final settings = await _load();
    final old = _find(settings.accounts, accountId);
    if (old == null) return;
    await _save(settings.withAccount(
      boardId == null
          ? old.copyWith(clearLastBoard: true)
          : old.copyWith(lastBoardId: boardId),
    ));
  }

  Future<void> _refreshDisplayName(String accountId) async {
    final settings = await _load();
    final account = _find(settings.accounts, accountId);
    if (account == null || !account.hasCredentials) return;
    if (account.displayName != null && account.displayName!.isNotEmpty) return;
    final client = _ref
        .read(appKernelProvider)
        .services
        .get<DeckClientFactory>()
        .create(account);
    final name = await client.fetchDisplayName();
    if (name != null) await renameDisplayName(accountId, name);
  }

  void _resetBoardSelection() {
    _ref.read(selectedBoardIdProvider.notifier).state = null;
    _ref.invalidate(boardsProvider);
    _ref.invalidate(boardProvider);
  }
}

final accountActionsProvider =
    Provider<AccountActions>((ref) => AccountActions(ref));

/// 写操作：**本地优先**。
///
/// 卡片和列的增删改都先把结果写进本地副本并立刻刷新界面（断网也照常可用），
/// 同时把等价的一次 REST 请求排进「待同步」队列，然后马上尝试推给服务器：
///
/// - 在线：推送成功后重新拉服务器数据，临时 id 换成真实 id；
/// - 断网：本地改动保留，队列留着，网络回来（重试定时器 / 手动刷新）时补发；
/// - 服务器明确拒绝（冲突、已被删）：丢掉这条操作，回落到服务器版本并提示。
///
/// 看板级的建/改名/删除需要联网才有意义（服务器要分配 id），断网时直接提示。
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

  Future<bool> createBoard(String title) async {
    final ok = await _remote((c) => c.createBoard(title));
    if (ok) {
      final client = _client!;
      // 刚建完板清单一定变了，这里必然 200；万一服务端回 304 就当失败处理。
      final boards = await client.fetchBoards();
      await _store?.writeBoards(boards);
      final created = boards.where((b) => b.title == title).toList();
      if (created.isNotEmpty) await selectBoard(created.first.id);
    }
    return ok;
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

  Future<bool> removeBoardMember(DeckBoard board, DeckAcl acl) => _remote(
      (c) => c.deleteBoardAcl(boardId: board.id, aclId: acl.id));

  // --- 标签（需要联网；标签是板的属性，改完重拉一次板就行） ---

  Future<bool> createBoardLabel(
    DeckBoard board,
    String title,
    String color,
  ) =>
      _remote((c) =>
          c.createLabel(boardId: board.id, title: title, color: color));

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
                    labels:
                        card.labels.where((l) => l.id != labelId).toList())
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
    return ok;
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
      {bool archived = true}) {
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
    return _apply(
      board: board,
      mutate: mutate,
      op: PendingOp(
        method: 'PUT',
        path: '/boards/${board.id}/stacks/${card.stackId}/cards/${card.id}',
        body: target.toWriteBody(ownerFallback: _ownerFallback),
        createdAt: DateTime.now(),
      ),
    );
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

    return _apply(
      board: board,
      mutate: mutate,
      op: PendingOp(
        method: 'DELETE',
        path: '/boards/${board.id}/stacks/${card.stackId}/cards/${card.id}',
        createdAt: DateTime.now(),
      ),
    );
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
      await client.updateStack(boardId: board.id, stack: stack, archived: false);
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

final deckActionsProvider = Provider<DeckActions>((ref) => DeckActions(ref));
