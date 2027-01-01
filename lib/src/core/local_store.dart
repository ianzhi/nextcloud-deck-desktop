// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'package:flutter_nc_deck/src/core/app_paths.dart';
import 'package:flutter_nc_deck/src/core/calendar_link.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/palette_query.dart';
import 'package:flutter_nc_deck/src/core/perf.dart';
import 'package:flutter_nc_deck/src/core/saved_view_record.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:sqflite/sqflite.dart';

/// 缓存里的一个看板 + 它是什么时候从服务器拉下来的。
class CachedBoard {
  const CachedBoard({required this.board, required this.fetchedAt});

  final DeckBoard board;
  final DateTime fetchedAt;
}

/// 缓存里的看板清单。
class CachedBoards {
  const CachedBoards({required this.boards, required this.fetchedAt});

  final List<DeckBoard> boards;
  final DateTime fetchedAt;
}

/// 缓存里某张卡片的评论。
class CachedComments {
  const CachedComments({required this.comments, required this.fetchedAt});

  final List<DeckComment> comments;
  final DateTime fetchedAt;
}

/// 搜索结果：一张卡片 + 它挂在哪个看板的哪一列，给搜索面板直接展示用。
class CardHit {
  const CardHit({
    required this.boardId,
    required this.stackId,
    required this.boardTitle,
    required this.stackTitle,
    required this.card,
  });

  final int boardId;
  final int stackId;
  final String boardTitle;
  final String stackTitle;
  final DeckCard card;
}

/// 命令面板的卡片命中：在普通 [CardHit] 上额外标出是否命中了评论。
class PaletteCardHit extends CardHit {
  const PaletteCardHit({
    required super.boardId,
    required super.stackId,
    required super.boardTitle,
    required super.stackTitle,
    required super.card,
    this.matchedComment = false,
  });

  final bool matchedComment;
}

/// 命令面板的看板命中。
class PaletteBoardHit {
  const PaletteBoardHit({
    required this.id,
    required this.title,
    required this.cardCount,
  });

  final int id;
  final String title;
  final int cardCount;
}

/// 一条离线写操作。
///
/// 直接按 HTTP 语义存（method + path + body），因为 Deck 的所有写操作最终
/// 都是一次 REST 调用；重放就是原样再发一次，不需要为每种操作写一遍逻辑。
class PendingOp {
  const PendingOp({
    required this.method,
    required this.path,
    this.body,
    required this.createdAt,
    this.localId,
    this.ocs = false,
    this.legacy = false,
    this.attempts = 0,
  });

  final String method;
  final String path;
  final Map<String, dynamic>? body;
  final DateTime createdAt;

  /// 离线新建的卡片/列用负数临时 id；这里记着它是谁，
  /// 这样同一条还没同步的新建之后又被改名、移动、删除时，可以直接改这条
  /// 请求，而不是往队列里塞一条指向临时 id 的死请求。
  final int? localId;

  /// 这条请求要不要走 OCS 前缀（评论、附件 OCS 版都在 `/ocs/v2.php/...` 下）。
  final bool ocs;

  /// 走 Deck 那组不带 `api/v1.0` 的老路由（列的排序在其下）。
  final bool legacy;

  /// 这一条因断网 / 凭证失效中断而被尝试重放的次数（仅展示用）。
  final int attempts;

  Map<String, dynamic> toJson() => {
        'method': method,
        'path': path,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        if (localId != null) 'localId': localId,
        if (ocs) 'ocs': true,
        if (legacy) 'legacy': true,
        'attempts': attempts,
      };

  factory PendingOp.fromJson(Map<String, dynamic> json) => PendingOp(
        method: json['method'] as String? ?? 'POST',
        path: json['path'] as String? ?? '',
        body: json['body'] is Map
            ? Map<String, dynamic>.from(json['body'] as Map)
            : null,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.now(),
        localId: (json['localId'] as num?)?.toInt(),
        ocs: json['ocs'] == true,
        legacy: json['legacy'] == true,
        attempts: (json['attempts'] as num?)?.toInt() ?? 0,
      );

  PendingOp copyWith({
    String? path,
    Map<String, dynamic>? body,
    int? attempts,
  }) =>
      PendingOp(
        method: method,
        path: path ?? this.path,
        body: body ?? this.body,
        createdAt: createdAt,
        localId: localId,
        ocs: ocs,
        legacy: legacy,
        attempts: attempts ?? this.attempts,
      );

  /// 给用户看的描述，例如「新建卡片」。
  String get describe {
    final s = DeckStrings.current;
    if (path.endsWith('/comments')) return s.queueOp('comments', method);
    if (path.contains('/cards')) return s.queueOp('cards', method);
    if (path.contains('/stacks')) return s.queueOp('stacks', method);
    if (path.contains('/boards')) return s.queueOp('boards', method);
    return '$method $path';
  }
}

/// 一条被服务器拒绝、还没处理掉的写操作。
///
/// 带着原因一起落盘：下次打开应用时用户还能看到「哪一块没同步、为什么」，
/// 然后选重推（用我的版本）还是丢弃（改用服务器版本）。
class FailedOp {
  const FailedOp({
    required this.seq,
    required this.op,
    required this.message,
    required this.failedAt,
  });

  /// 表里自增的主键，删除 / 定位用。
  final int seq;
  final PendingOp op;
  final String message;
  final DateTime failedAt;

  /// 给用户看的描述，例如「修改卡片」。
  String get label => op.describe;
}

/// 单账号的本地存储：看板缓存 + 离线操作队列，存在一个 SQLite 库里。
///
/// 落盘位置：`<Application Support>/deck-cache/<account>/cache.db`，一个账号
/// 一个库（同一台机器上多账号、多服务器之间互不干扰）。缓存只是**副本**，
/// 删除它不会丢任何服务器数据；但**离线队列不是副本**——那是用户还没发出去
/// 的真实改动，所以缓存和队列写在同一个库里、同一个事务里，不会出现「缓存
/// 写进去了、队列没写进去」的半截状态。
///
/// 引擎选择：Android / iOS 走系统自带的 SQLite（`sqflite` 平台通道），桌面和
/// 测试走 `sqflite_common_ffi`（同样用系统库）。这样 APK 里不用塞一份
/// `libsqlite3.so`，F-Droid 的源码构建和二进制扫描都不会卡。
///
/// 表结构（`PRAGMA user_version = 1`）：
/// - `boards` / `board_details`：看板清单与看板详情快照（整份 JSON）
/// - `stacks` / `cards` / `labels` / `card_labels`：从快照里摊平出来的行，
///   给以后的搜索、到期视图用；一次写入是一个事务，和快照永远一致
/// - `comments` / `comment_sync`：卡片评论与每张卡的拉取时间
/// - `pending_ops`：离线写队列
class LocalStore {
  LocalStore({required this.accountId, Directory? root}) : _root = root;

  final String accountId;
  Directory? _root;
  Database? _db;

  /// 库文件在账号目录里的名字。
  static const String databaseFile = 'cache.db';

  /// 当前库结构版本（`PRAGMA user_version`）。加字段就加一，并在
  /// [_upgradeSchema] 里写对应的 `ALTER TABLE`。
  ///
  /// v2：加 `failed_ops`（服务器拒绝的写操作，等用户决定重推还是丢弃）。
  ///
  /// v3：`pending_ops` 加 `attempts`（这一趟离线改动被尝试重放的次数，
  /// 只用于同步详情里展示，不参与重放逻辑）。
  ///
  /// v4：加 `saved_views`（板内保存的筛选视图预设，仅本机、按账号分库）。
  ///
  /// v5：加 `card_fts` 全文索引（标题/描述/已缓存评论，中文 bigram 预处理）。
  /// 这是可随时重建的派生副本，建表失败（极少数无 FTS5 的系统 SQLite）时
  /// [_ftsSupported] 置 false，搜索自动退回 LIKE，不影响任何主数据。
  static const int schemaVersion = 5;

  /// 当前库是否支持并成功建立了 FTS5 索引。运行时探测，失败后本进程走 LIKE。
  bool _ftsSupported = true;

  /// 设置页用来提示「当前为兼容搜索」；重建失败也会把它置为 false。
  bool get ftsSupported => _ftsSupported;

  /// 首次搜索前的一次性回填去重（老库升到 v5 后后台补齐索引）。
  Future<void>? _ftsBackfillFuture;

  /// 测试可以把库换成内存库，不用落盘。
  static DatabaseFactory? debugFactoryOverride;

  static DatabaseFactory get _factory {
    final override = debugFactoryOverride;
    if (override != null) return override;
    if (Platform.isAndroid || Platform.isIOS) return databaseFactory;
    // 桌面和 `flutter test`：FFI 读系统的 libsqlite3。
    // Windows 不自带 sqlite3.dll，打包时把它放在 exe 旁边（tools/prepare-windows-bundle.ps1）；
    // Linux 由发行版的 libsqlite3-0 提供（.deb 里写在 Depends）。
    ffi.sqfliteFfiInit();
    return ffi.databaseFactoryFfi;
  }

  static String _safeName(String id) =>
      id.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  Future<Directory> _dir() async {
    if (_root != null) return _root!;
    final base = await AppPaths.support();
    final dir = Directory('${base.path}/deck-cache/${_safeName(accountId)}');
    await dir.create(recursive: true);
    _root = dir;
    return dir;
  }

  Future<Database> _database() {
    final existing = _db;
    if (existing != null) return Future.value(existing);
    // 启动时「看板清单」和「当前看板」两个读操作是同时发起的。以前这里只判
    // `_db == null`，两边都会走到 openDatabase，等于同一份库开两遍——WAL 恢复、
    // 建表 / PRAGMA 全做两次，实测把首屏缓存读取拖到 0.5~1.1s。
    // 现在把「正在开」的 Future 存下来，后来者直接等同一个。
    return _opening ??= _open();
  }

  Future<Database>? _opening;

  Future<Database> _open() async {
    final span = Perf.span('cache.open');
    try {
      final dir = await _dir();
      span.lap('目录就绪');
      final db = await _factory.openDatabase(
        '${dir.path}/$databaseFile',
        options: OpenDatabaseOptions(
          version: schemaVersion,
          onConfigure: _configure,
          onCreate: (db, _) => _createSchema(db),
          onUpgrade: _upgradeSchema,
        ),
      );
      span.lap('openDatabase 返回');
      _db = db;
      span.end(note: 'ok');
      return db;
    } catch (e) {
      // 失败要把这个 Future 清掉，否则后面所有读写都拿到同一个失败。
      _opening = null;
      span.end(note: '失败');
      rethrow;
    }
  }

  /// 预热：只把库打开，不查任何东西。
  ///
  /// 开库要付三笔钱——平台通道取目录、隔离区起来、WAL 恢复（这台机器上
  /// 合计 300~500ms）。这件事和首帧无关，放到首帧之后后台做，用户第一次
  /// 进看板时库已经是热的。
  Future<void> ensureOpen() async {
    await _databaseOrNull();
  }

  /// 缓存库打不开时（磁盘满、库文件损坏等）不要把整个应用拖死：
  /// 记下原因、之后所有读写都变成空操作，界面退回纯在线模式。
  bool _unavailable = false;
  Object? _unavailableReason;

  /// 这个账号的本地缓存是否已经降级为「不可用」。
  bool get isBroken => _unavailable;

  /// 打不开缓存时的原因，给设置页/日志用。
  Object? get unavailableReason => _unavailableReason;

  /// 已经退役（[close] 调过）：之后所有读写都是空操作，不再自动重开。
  ///
  /// 少了这一条，切账号时关掉的库会被一个还在跑的异步读写悄悄打开——新账号
  /// 用新实例、旧实例又被重开，连接数反而多一条。
  bool _closed = false;

  Future<Database?> _databaseOrNull() async {
    if (_closed || _unavailable) return null;
    try {
      return await _database();
    } catch (e) {
      _unavailable = true;
      _unavailableReason = e;
      return null;
    }
  }

  Future<void> _configure(Database db) async {
    // WAL：进程被杀 / 断电时已提交的事务不会丢，也不会写坏文件。
    await db.rawQuery('PRAGMA journal_mode = WAL');
    await db.execute('PRAGMA synchronous = NORMAL');
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _upgradeSchema(Database db, int from, int to) async {
    // 逐级往上补，别写成 `if (from == 1)`：跨版本升级要能一路走过来。
    if (from < 2) {
      await db.execute(_failedOpsTable);
    }
    if (from < 3) {
      // 老库的队列里可能还有用户没发出去的真实改动，只加一列、不动任何行。
      // 补列前先确认列不存在：开发期可能出现「列已加、user_version 却没
      // 推进」的漂移库，无条件 ALTER 会因 duplicate column 让整个库打不开。
      await _addColumnIfMissing(
        db,
        table: 'pending_ops',
        column: 'attempts',
        ddl: 'ALTER TABLE pending_ops ADD COLUMN attempts '
            'INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (from < 4) {
      await db.execute(_savedViewsTable);
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_saved_views_board '
        'ON saved_views (board_id, sort_index)',
      );
    }
    if (from < 5) {
      // 派生搜索索引：建不出来（无 FTS5）也不能挡住升级，搜索会退回 LIKE。
      await _createFtsTable(db);
    }
  }

  /// 建全文索引虚表。独立于普通建表 batch：个别系统 SQLite 没编译 FTS5，
  /// 一条虚表失败不该让整个缓存库打不开。
  Future<void> _createFtsTable(DatabaseExecutor db) async {
    try {
      await db.execute(_cardFtsTable);
      _ftsSupported = true;
    } catch (_) {
      _ftsSupported = false;
    }
  }

  static const String _cardFtsTable = '''
      CREATE VIRTUAL TABLE IF NOT EXISTS card_fts USING fts5(
        title,
        body,
        comments,
        card_id UNINDEXED,
        board_id UNINDEXED,
        tokenize = 'unicode61'
      )''';

  /// 仅当 [table] 还没有 [column] 时执行 [ddl]（一条 ADD COLUMN），
  /// 让逐级迁移可重入：版本号因任何原因滞后时，已经加过的列不会让开库失败。
  Future<void> _addColumnIfMissing(
    DatabaseExecutor db, {
    required String table,
    required String column,
    required String ddl,
  }) async {
    final fields = await db.rawQuery('PRAGMA table_info($table)');
    final exists = fields.any((row) => row['name'] == column);
    if (!exists) await db.execute(ddl);
  }

  Future<void> _createSchema(Database db) async {
    // sqflite 的 execute 一次只能跑一条语句，所以逐条来（整包放进一个 batch）。
    final batch = db.batch();
    for (final statement in _schemaStatements) {
      batch.execute(statement);
    }
    await batch.commit(noResult: true);
    await _createFtsTable(db);
    // 新库的 FTS 由 writeBoard 实时维护，直接标记已回填，避免首次搜索时
    // 把空库再全量重建一遍。老库升级不走这里，由首次搜索触发回填。
    if (_ftsSupported) {
      await _writeMeta(db, _ftsBackfilledKey, '1');
    }
  }

  static const List<String> _schemaStatements = [
    '''
      CREATE TABLE IF NOT EXISTS meta (
        key   TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )''',
    '''
      CREATE TABLE IF NOT EXISTS boards (
        id       INTEGER PRIMARY KEY,
        title    TEXT NOT NULL DEFAULT '',
        position INTEGER NOT NULL DEFAULT 0,
        json     TEXT NOT NULL
      )''',
    '''
      CREATE TABLE IF NOT EXISTS board_details (
        board_id   INTEGER PRIMARY KEY,
        fetched_at TEXT NOT NULL,
        json       TEXT NOT NULL
      )''',
    '''
      CREATE TABLE IF NOT EXISTS stacks (
        id       INTEGER PRIMARY KEY,
        board_id INTEGER NOT NULL,
        title    TEXT NOT NULL DEFAULT '',
        position INTEGER NOT NULL DEFAULT 0,
        archived INTEGER NOT NULL DEFAULT 0,
        json     TEXT NOT NULL
      )''',
    '''
      CREATE TABLE IF NOT EXISTS cards (
        id          INTEGER PRIMARY KEY,
        board_id    INTEGER NOT NULL,
        stack_id    INTEGER NOT NULL,
        title       TEXT NOT NULL DEFAULT '',
        description TEXT NOT NULL DEFAULT '',
        due_date    TEXT,
        done        TEXT,
        position    INTEGER NOT NULL DEFAULT 0,
        archived    INTEGER NOT NULL DEFAULT 0,
        json        TEXT NOT NULL
      )''',
    '''
      CREATE TABLE IF NOT EXISTS labels (
        id       INTEGER PRIMARY KEY,
        board_id INTEGER NOT NULL,
        title    TEXT NOT NULL DEFAULT '',
        color    TEXT NOT NULL DEFAULT ''
      )''',
    '''
      CREATE TABLE IF NOT EXISTS card_labels (
        card_id  INTEGER NOT NULL,
        label_id INTEGER NOT NULL,
        PRIMARY KEY (card_id, label_id)
      )''',
    '''
      CREATE TABLE IF NOT EXISTS comments (
        card_id    INTEGER NOT NULL,
        id         INTEGER NOT NULL,
        position   INTEGER NOT NULL DEFAULT 0,
        message    TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL DEFAULT '',
        json       TEXT NOT NULL,
        PRIMARY KEY (card_id, id)
      )''',
    '''
      CREATE TABLE IF NOT EXISTS comment_sync (
        card_id    INTEGER PRIMARY KEY,
        fetched_at TEXT NOT NULL
      )''',
    '''
      CREATE TABLE IF NOT EXISTS pending_ops (
        seq        INTEGER PRIMARY KEY AUTOINCREMENT,
        method     TEXT NOT NULL,
        path       TEXT NOT NULL,
        body       TEXT,
        created_at TEXT NOT NULL,
        local_id   INTEGER,
        ocs        INTEGER NOT NULL DEFAULT 0,
        legacy     INTEGER NOT NULL DEFAULT 0,
        attempts   INTEGER NOT NULL DEFAULT 0
      )''',
    'CREATE INDEX IF NOT EXISTS idx_stacks_board ON stacks (board_id)',
    'CREATE INDEX IF NOT EXISTS idx_cards_board ON cards (board_id)',
    'CREATE INDEX IF NOT EXISTS idx_cards_stack ON cards (stack_id)',
    'CREATE INDEX IF NOT EXISTS idx_cards_due ON cards (due_date)',
    _failedOpsTable,
    'CREATE INDEX IF NOT EXISTS idx_pending_local ON pending_ops (local_id)',
    _savedViewsTable,
    'CREATE INDEX IF NOT EXISTS idx_saved_views_board '
        'ON saved_views (board_id, sort_index)',
  ];

  /// 保存的视图：板内一组筛选条件 + 看板模式的本机预设。
  /// 按账号分库所以不带账号列；删看板时随 [deleteBoard] 一起清理。
  static const String _savedViewsTable = '''
      CREATE TABLE IF NOT EXISTS saved_views (
        id          INTEGER PRIMARY KEY AUTOINCREMENT,
        board_id    INTEGER NOT NULL,
        name        TEXT NOT NULL,
        filter_json TEXT NOT NULL,
        view_mode   TEXT NOT NULL DEFAULT 'columns',
        sort_index  INTEGER NOT NULL DEFAULT 0,
        created_at  TEXT NOT NULL,
        updated_at  TEXT NOT NULL
      )''';

  /// 同步失败（服务器明确拒绝）的写操作。
  ///
  /// 单独一张表而不是塞回 `pending_ops`：队列是「还没发出去、会自动重试」，
  /// 这里是「发过了、被拒绝、等用户拍板」，两者的生命周期不同。
  /// 落盘是为了跨重启还在——否则关一次应用，用户的改动就真的没了。
  static const String _failedOpsTable = '''
      CREATE TABLE IF NOT EXISTS failed_ops (
        seq        INTEGER PRIMARY KEY AUTOINCREMENT,
        method     TEXT NOT NULL,
        path       TEXT NOT NULL,
        body       TEXT,
        created_at TEXT NOT NULL,
        local_id   INTEGER,
        ocs        INTEGER NOT NULL DEFAULT 0,
        legacy     INTEGER NOT NULL DEFAULT 0,
        message    TEXT NOT NULL DEFAULT '',
        failed_at  TEXT NOT NULL
      )''';

  // --- meta ---

  Future<String?> _readMeta(DatabaseExecutor db, String key) async {
    final rows = await db.rawQuery('SELECT value FROM meta WHERE key = ?', [
      key,
    ]);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> _writeMeta(
    DatabaseExecutor db,
    String key,
    String value,
  ) async {
    // 整行替换，不用 `ON CONFLICT`：老的系统 SQLite（Android 8 及以前）
    // 还不支持 upsert 语法。
    await db.rawInsert(
      'INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)',
      [key, value],
    );
  }

  // --- ETag 台账（条件请求用，跟缓存数据一起按账号分库） ---

  static String _etagKey(String key) => 'etag.$key';

  Future<String?> readEtag(String key) async {
    final db = await _databaseOrNull();
    if (db == null) return null;
    return _readMeta(db, _etagKey(key));
  }

  Future<void> writeEtag(String key, String etag) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    await _writeMeta(db, _etagKey(key), etag);
  }

  // --- 纯本地空间的永久 id 发号 ---

  /// 取下一个本地对象 id：单调递减的负数（`-1, -2, …`）。
  ///
  /// 服务器 id 恒为正，因此本地 id 不会与将来同步回来的对象冲突；序列存在
  /// meta 表里，重启后继续递增，不像临时 id 那样依赖时间戳（同微秒连续新建
  /// 理论上可能撞）。库不可用时退回时间戳负数，保证调用方仍能拿到一个值。
  Future<int> nextLocalId() async {
    final db = await _databaseOrNull();
    if (db == null) {
      return -DateTime.now().microsecondsSinceEpoch;
    }
    return db.transaction((txn) async {
      final raw = await _readMeta(txn, 'local_id_seq');
      final seq = (int.tryParse(raw ?? '') ?? 0) + 1;
      await _writeMeta(txn, 'local_id_seq', '$seq');
      return -seq;
    });
  }

  // --- 最近一次成功同步（按账号分库，天然隔离） ---

  static const String _lastSyncKey = 'sync_last_success_at';

  Future<DateTime?> readLastSyncAt() async {
    final db = await _databaseOrNull();
    if (db == null) return null;
    final raw = await _readMeta(db, _lastSyncKey);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> writeLastSyncAt(DateTime time) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    await _writeMeta(db, _lastSyncKey, time.toIso8601String());
  }

  // --- 系统日历对照表（卡片 id → 日程绑定 + 上次同步基线） ---

  static const String _calendarEventsKey = 'calendar_events';

  /// 读过一次就留在内存里：每张卡保存都要用，不值得每次回表。
  Map<int, CalendarLink>? _calendarLinks;

  Future<Map<int, CalendarLink>> readCalendarLinks() async {
    final cached = _calendarLinks;
    if (cached != null) return Map<int, CalendarLink>.of(cached);
    final db = await _databaseOrNull();
    if (db == null) return <int, CalendarLink>{};
    final raw = await _readMeta(db, _calendarEventsKey);
    var links = <int, CalendarLink>{};
    if (raw != null && raw.isNotEmpty) {
      try {
        links = CalendarLink.decodeAll(jsonDecode(raw));
      } catch (_) {
        // 坏数据当没有：最坏结果是重写一遍日程。
      }
    }
    _calendarLinks = links;
    return Map<int, CalendarLink>.of(links);
  }

  Future<void> writeCalendarLinks(Map<int, CalendarLink> links) async {
    _calendarLinks = Map<int, CalendarLink>.of(links);
    final db = await _databaseOrNull();
    if (db == null) return;
    await _writeMeta(db, _calendarEventsKey, CalendarLink.encodeAll(links));
  }

  DateTime _dateOf(String? raw) =>
      DateTime.tryParse(raw ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);

  // --- 看板清单 ---

  Future<CachedBoards?> readBoards() async {
    final db = await _databaseOrNull();
    if (db == null) return null;
    final fetchedAt = await _readMeta(db, 'boards_fetched_at');
    if (fetchedAt == null) return null;
    final rows =
        await db.rawQuery('SELECT json FROM boards ORDER BY position, id');
    return CachedBoards(
      boards: rows
          .map((row) => DeckBoard.fromJson(
                jsonDecode(row['json'] as String) as Map<String, dynamic>,
              ))
          .toList(),
      fetchedAt: _dateOf(fetchedAt),
    );
  }

  Future<void> writeBoards(
    List<DeckBoard> boards, {
    DateTime? fetchedAt,
  }) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    final stamp = (fetchedAt ?? DateTime.now()).toIso8601String();
    await db.transaction((txn) async {
      final batch = txn.batch();
      batch.execute('DELETE FROM boards');
      for (var i = 0; i < boards.length; i++) {
        final board = boards[i];
        batch.rawInsert(
          'INSERT INTO boards (id, title, position, json) VALUES (?, ?, ?, ?)',
          [board.id, board.title, i, jsonEncode(board.toJson())],
        );
      }
      await batch.commit(noResult: true);
      await _writeMeta(txn, 'boards_fetched_at', stamp);
    });
  }

  // --- 单个看板详情 ---

  Future<CachedBoard?> readBoard(int boardId) async {
    final db = await _databaseOrNull();
    if (db == null) return null;
    final rows = await db.rawQuery(
      'SELECT json, fetched_at FROM board_details WHERE board_id = ?',
      [boardId],
    );
    if (rows.isEmpty) return null;
    return CachedBoard(
      board: DeckBoard.fromJson(
        jsonDecode(rows.first['json'] as String) as Map<String, dynamic>,
      ),
      fetchedAt: _dateOf(rows.first['fetched_at'] as String?),
    );
  }

  /// 写一份看板快照：整份 JSON + 摊平出来的列/卡片/标签，一个事务。
  ///
  /// 整份写进同一个 batch：sqflite 每条 `execute` 都是一次 isolate 往返，
  /// 21 张卡逐条 await 就是三十多次往返，卡片一多这块直接进百毫秒量级；
  /// batch 把整批合成一条消息，事务语义不变。
  Future<void> writeBoard(DeckBoard board, {DateTime? fetchedAt}) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    final stamp = (fetchedAt ?? DateTime.now()).toIso8601String();
    await db.transaction((txn) async {
      // 评论不随看板快照下发，重建卡片索引前先把该板已缓存的评论聚合出来。
      final commentRows = await txn.rawQuery(
        "SELECT card_id, group_concat(message, ' ') AS msgs "
        'FROM comments WHERE card_id IN '
        '(SELECT id FROM cards WHERE board_id = ?) GROUP BY card_id',
        [board.id],
      );
      final commentsByCard = <int, String>{
        for (final r in commentRows)
          (r['card_id'] as num).toInt(): (r['msgs'] as String?) ?? '',
      };

      final batch = txn.batch();
      if (_ftsSupported) {
        batch.execute('DELETE FROM card_fts WHERE board_id = ?', [board.id]);
      }
      batch.rawInsert(
        'INSERT OR REPLACE INTO board_details (board_id, fetched_at, json) '
        'VALUES (?, ?, ?)',
        [board.id, stamp, jsonEncode(board.toJson())],
      );
      batch.execute(
        'DELETE FROM card_labels WHERE card_id IN '
        '(SELECT id FROM cards WHERE board_id = ?)',
        [board.id],
      );
      batch.execute('DELETE FROM cards WHERE board_id = ?', [board.id]);
      batch.execute('DELETE FROM stacks WHERE board_id = ?', [board.id]);
      batch.execute('DELETE FROM labels WHERE board_id = ?', [board.id]);

      for (final label in board.labels) {
        batch.rawInsert(
          'INSERT OR REPLACE INTO labels (id, board_id, title, color) '
          'VALUES (?, ?, ?, ?)',
          [label.id, board.id, label.title, label.color],
        );
      }
      final stacks = [...board.stacks]
        ..sort((a, b) => a.order.compareTo(b.order));
      for (final stack in stacks) {
        batch.rawInsert(
          'INSERT OR REPLACE INTO stacks '
          '(id, board_id, title, position, archived, json) '
          'VALUES (?, ?, ?, ?, ?, ?)',
          [
            stack.id,
            board.id,
            stack.title,
            stack.order,
            stack.archived ? 1 : 0,
            jsonEncode(stack.toJson()),
          ],
        );
        for (final card in stack.cards) {
          batch.rawInsert(
            'INSERT OR REPLACE INTO cards (id, board_id, stack_id, title, '
            'description, due_date, done, position, archived, json) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [
              card.id,
              board.id,
              stack.id,
              card.title,
              card.description,
              card.dueDate?.toIso8601String(),
              card.done?.toIso8601String(),
              card.order,
              card.archived ? 1 : 0,
              jsonEncode(card.toJson()),
            ],
          );
          for (final label in card.labels) {
            batch.rawInsert(
              'INSERT OR IGNORE INTO card_labels (card_id, label_id) '
              'VALUES (?, ?)',
              [card.id, label.id],
            );
          }
          if (_ftsSupported) {
            batch.rawInsert(
              'INSERT INTO card_fts '
              '(rowid, title, body, comments, card_id, board_id) '
              'VALUES (?, ?, ?, ?, ?, ?)',
              [
                card.id,
                _ftsText(card.title),
                _ftsText(card.description),
                _ftsText(commentsByCard[card.id] ?? ''),
                card.id,
                board.id,
              ],
            );
          }
        }
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> deleteBoard(int boardId) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    await db.transaction((txn) async {
      if (_ftsSupported) {
        await txn.execute('DELETE FROM card_fts WHERE board_id = ?', [boardId]);
      }
      await txn.execute(
        'DELETE FROM card_labels WHERE card_id IN '
        '(SELECT id FROM cards WHERE board_id = ?)',
        [boardId],
      );
      await txn.execute('DELETE FROM cards WHERE board_id = ?', [boardId]);
      await txn.execute('DELETE FROM stacks WHERE board_id = ?', [boardId]);
      await txn.execute('DELETE FROM labels WHERE board_id = ?', [boardId]);
      await txn.execute('DELETE FROM board_details WHERE board_id = ?', [
        boardId,
      ]);
      await txn.execute('DELETE FROM saved_views WHERE board_id = ?', [
        boardId,
      ]);
      // 看板清单里的那一行也要删，否则列表还会显示一个已经没了的看板。
      await txn.execute('DELETE FROM boards WHERE id = ?', [boardId]);
    });
  }

  // --- 保存的视图（板内筛选预设，仅本机） ---

  /// 某块看板下的全部视图，按排序位、创建顺序返回。库不可用时返回空。
  Future<List<SavedViewRecord>> readSavedViews(int boardId) async {
    final db = await _databaseOrNull();
    if (db == null) return const [];
    final rows = await db.rawQuery(
      'SELECT * FROM saved_views WHERE board_id = ? '
      'ORDER BY sort_index, id',
      [boardId],
    );
    return rows.map(SavedViewRecord.fromRow).toList();
  }

  /// 新建一条视图，返回本地自增 id；库不可用时返回 -1。
  Future<int> insertSavedView(SavedViewRecord view) async {
    final db = await _databaseOrNull();
    if (db == null) return -1;
    final row = view.toRow()..remove('id');
    return db.insert('saved_views', row);
  }

  /// 更新视图的可变字段；[updatedAt] 自动刷新。
  Future<void> updateSavedView(
    int id, {
    String? name,
    String? filterJson,
    String? viewMode,
    int? sortIndex,
  }) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    final values = <String, Object?>{
      'updated_at': DateTime.now().toIso8601String(),
      if (name != null) 'name': name,
      if (filterJson != null) 'filter_json': filterJson,
      if (viewMode != null) 'view_mode': viewMode,
      if (sortIndex != null) 'sort_index': sortIndex,
    };
    await db.update(
      'saved_views',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteSavedView(int id) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    await db.delete('saved_views', where: 'id = ?', whereArgs: [id]);
  }

  // --- 查询（给搜索 / 到期视图用） ---

  /// 到期日在 [before] 之前、且没归档的卡片；默认不含已完成的卡。
  Future<List<DeckCard>> cardsDueBefore(
    DateTime before, {
    int? boardId,
    bool includeDone = false,
  }) async {
    final db = await _databaseOrNull();
    if (db == null) return const [];
    final rows = await db.rawQuery(
      'SELECT json FROM cards WHERE archived = 0 AND due_date IS NOT NULL '
      'AND due_date < ? '
      '${includeDone ? '' : 'AND done IS NULL '}'
      '${boardId == null ? '' : 'AND board_id = ? '}'
      'ORDER BY due_date',
      [before.toIso8601String(), if (boardId != null) boardId],
    );
    return rows
        .map((row) => DeckCard.fromJson(
              jsonDecode(row['json'] as String) as Map<String, dynamic>,
            ))
        .toList();
  }

  /// 标题/描述里含关键字的卡片（大小写不敏感）。
  Future<List<DeckCard>> searchCards(String query, {int? boardId}) async {
    final keyword = query.trim();
    if (keyword.isEmpty) return const [];
    final db = await _databaseOrNull();
    if (db == null) return const [];
    final pattern =
        '%${keyword.replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    final rows = await db.rawQuery(
      'SELECT json FROM cards WHERE archived = 0 '
      "AND (title LIKE ? ESCAPE '\\' OR description LIKE ? ESCAPE '\\') "
      '${boardId == null ? '' : 'AND board_id = ? '}'
      'ORDER BY board_id, stack_id, position',
      [pattern, pattern, if (boardId != null) boardId],
    );
    return rows
        .map((row) => DeckCard.fromJson(
              jsonDecode(row['json'] as String) as Map<String, dynamic>,
            ))
        .toList();
  }

  /// 带看板/列标题的搜索命中，搜索面板要按看板分组显示。
  Future<List<CardHit>> searchCardHits(String query, {int? boardId}) async {
    final keyword = query.trim();
    if (keyword.isEmpty) return const [];
    final db = await _databaseOrNull();
    if (db == null) return const [];
    final pattern =
        '%${keyword.replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    final rows = await db.rawQuery(
      'SELECT c.json, c.board_id, c.stack_id, '
      'b.title AS board_title, s.title AS stack_title '
      'FROM cards c '
      'LEFT JOIN boards b ON b.id = c.board_id '
      'LEFT JOIN stacks s ON s.id = c.stack_id '
      'WHERE c.archived = 0 '
      "AND (c.title LIKE ? ESCAPE '\\' OR c.description LIKE ? ESCAPE '\\') "
      '${boardId == null ? '' : 'AND c.board_id = ? '}'
      'ORDER BY c.board_id, c.stack_id, c.position',
      [pattern, pattern, if (boardId != null) boardId],
    );
    return rows
        .map((row) => CardHit(
              boardId: row['board_id'] as int,
              stackId: row['stack_id'] as int,
              boardTitle: (row['board_title'] as String?) ?? '',
              stackTitle: (row['stack_title'] as String?) ?? '',
              card: DeckCard.fromJson(
                jsonDecode(row['json'] as String) as Map<String, dynamic>,
              ),
            ))
        .toList();
  }

  // --- 命令面板：结构化 + 全文检索、最近记录、索引维护 ---

  static const String _ftsBackfilledKey = 'fts_backfilled_v5';
  static const String _recentPaletteKey = 'palette_recent_v1';

  String _likePattern(String value) => '%${escapeLike(value)}%';

  /// 写进 FTS 列的文档文本：[tokenizeForFts] 产出的词元用空格拼回一个字符串
  /// （FTS 列绑定只接受标量，不能直接传 List）。
  String _ftsText(String raw) => tokenizeForFts(raw).join(' ');

  /// 命令面板卡片检索：结构化条件（看板/列/标签/到期/状态）+ 全文词。
  ///
  /// 全文优先走 bigram FTS（按 bm25 rank 排序）；FTS 不可用、或查询里有
  /// 单字中文等 bigram 覆盖不到的词时，退回标题/描述/评论的 LIKE。
  /// 归档默认排除，除非显式 `is:archived` / `is:all`。
  Future<List<PaletteCardHit>> searchPaletteCards(
    PaletteQuery query, {
    int limit = 80,
  }) async {
    final db = await _databaseOrNull();
    if (db == null) return const [];
    await ensureSearchBackfilled();

    final where = <String>[];
    final args = <Object?>[];

    switch (query.archived) {
      case PaletteArchived.only:
        where.add('c.archived = 1');
        break;
      case PaletteArchived.exclude:
        where.add('c.archived = 0');
        break;
      case PaletteArchived.include:
        break;
    }

    if (query.done == true) where.add('c.done IS NOT NULL');
    if (query.done == false) where.add('c.done IS NULL');

    if (query.board != null) {
      final v = query.board!;
      where.add(
        "(b.title LIKE ? ESCAPE '\\' OR CAST(c.board_id AS TEXT) = ?)",
      );
      args.addAll([_likePattern(v), v]);
    }
    if (query.stack != null) {
      where.add("s.title LIKE ? ESCAPE '\\'");
      args.add(_likePattern(query.stack!));
    }
    if (query.labels.isNotEmpty) {
      final ors = <String>[];
      for (final label in query.labels) {
        ors.add(
          'EXISTS(SELECT 1 FROM card_labels cl '
          'JOIN labels lb ON lb.id = cl.label_id '
          "WHERE cl.card_id = c.id AND lb.title LIKE ? ESCAPE '\\')",
        );
        args.add(_likePattern(label));
      }
      where.add('(${ors.join(' OR ')})');
    }

    if (query.due != null) {
      final now = DateTime.now();
      DateTime dayStart(DateTime d) => DateTime(d.year, d.month, d.day);
      final today = dayStart(now);
      switch (query.due!) {
        case PaletteDue.overdue:
          where.add(
            'c.done IS NULL AND c.due_date IS NOT NULL '
            'AND datetime(c.due_date) < datetime(?)',
          );
          args.add(now.toIso8601String());
          break;
        case PaletteDue.today:
          final end = today.add(const Duration(days: 1));
          where.add(
            'datetime(c.due_date) >= datetime(?) '
            'AND datetime(c.due_date) < datetime(?)',
          );
          args.addAll([
            today.toIso8601String(),
            end.toIso8601String(),
          ]);
          break;
        case PaletteDue.tomorrow:
          final start = today.add(const Duration(days: 1));
          final end = start.add(const Duration(days: 1));
          where.add(
            'datetime(c.due_date) >= datetime(?) '
            'AND datetime(c.due_date) < datetime(?)',
          );
          args.addAll([
            start.toIso8601String(),
            end.toIso8601String(),
          ]);
          break;
        case PaletteDue.week:
          final monday = today.subtract(Duration(days: now.weekday - 1));
          final nextMonday = monday.add(const Duration(days: 7));
          where.add(
            'datetime(c.due_date) >= datetime(?) '
            'AND datetime(c.due_date) < datetime(?)',
          );
          args.addAll([
            monday.toIso8601String(),
            nextMonday.toIso8601String(),
          ]);
          break;
        case PaletteDue.none:
          where.add('c.due_date IS NULL');
          break;
      }
    }

    final ftsExpr =
        query.terms.isEmpty ? null : buildFtsMatchExpression(query.terms);
    final useFts = ftsExpr != null && _ftsSupported;
    final orderArgs = <Object?>[];

    if (query.terms.isNotEmpty) {
      if (useFts) {
        where.add('card_fts MATCH ?');
        args.add(ftsExpr);
      } else {
        final ands = <String>[];
        for (final term in query.terms) {
          final p = _likePattern(term);
          ands.add(
            "(c.title LIKE ? ESCAPE '\\' "
            "OR c.description LIKE ? ESCAPE '\\' "
            'OR EXISTS(SELECT 1 FROM comments cm '
            "WHERE cm.card_id = c.id AND cm.message LIKE ? ESCAPE '\\'))",
          );
          args.addAll([p, p, p]);
        }
        where.add(ands.join(' AND '));
      }
    }

    final orderBy = StringBuffer();
    if (useFts) {
      orderBy.write('card_fts.rank, ');
    } else if (query.terms.isNotEmpty) {
      final p = _likePattern(query.terms.first);
      orderBy.write(
        "CASE WHEN c.title LIKE ? ESCAPE '\\' THEN 0 "
        "WHEN c.description LIKE ? ESCAPE '\\' THEN 1 ELSE 2 END, ",
      );
      orderArgs.addAll([p, p]);
    }
    orderBy.write(
      'c.due_date IS NULL, datetime(c.due_date), '
      'c.board_id, c.stack_id, c.position',
    );

    final sql = StringBuffer()
      ..write(
        'SELECT c.id AS card_id, c.json, c.board_id, c.stack_id, '
        'b.title AS board_title, s.title AS stack_title '
        'FROM cards c ',
      )
      ..write(
        useFts
            ? 'INNER JOIN card_fts ON card_fts.rowid = c.id '
            : '',
      )
      ..write('LEFT JOIN boards b ON b.id = c.board_id ')
      ..write('LEFT JOIN stacks s ON s.id = c.stack_id ')
      ..write('WHERE ${where.join(' AND ')} ')
      ..write('ORDER BY $orderBy LIMIT ?');

    final rows = await db.rawQuery(
      sql.toString(),
      [...args, ...orderArgs, limit],
    );
    if (rows.isEmpty) return const [];

    // 评论命中标记：只对本页 id 再查一次，避免在主查询里塞重复参数。
    final commentHits = <int>{};
    if (query.terms.isNotEmpty) {
      final ids = rows
          .map((r) => (r['card_id'] as num).toInt())
          .toList(growable: false);
      final placeholders = List.filled(ids.length, '?').join(',');
      final commentOrs = query.terms
          .map((_) => "message LIKE ? ESCAPE '\\'")
          .join(' OR ');
      final cRows = await db.rawQuery(
        'SELECT DISTINCT card_id FROM comments '
        'WHERE card_id IN ($placeholders) AND ($commentOrs)',
        [
          ...ids,
          ...query.terms.map(_likePattern),
        ],
      );
      for (final r in cRows) {
        commentHits.add((r['card_id'] as num).toInt());
      }
    }

    return rows.map((row) {
      final card = DeckCard.fromJson(
        jsonDecode(row['json'] as String) as Map<String, dynamic>,
      );
      return PaletteCardHit(
        boardId: (row['board_id'] as num).toInt(),
        stackId: (row['stack_id'] as num).toInt(),
        boardTitle: (row['board_title'] as String?) ?? '',
        stackTitle: (row['stack_title'] as String?) ?? '',
        card: card,
        matchedComment: commentHits.contains(card.id),
      );
    }).toList();
  }

  /// 命令面板的看板分组：按标题模糊匹配，附带未归档卡片数。
  Future<List<PaletteBoardHit>> searchPaletteBoards(
    String text, {
    int limit = 5,
  }) async {
    final keyword = text.trim();
    final db = await _databaseOrNull();
    if (db == null || keyword.isEmpty) return const [];
    final rows = await db.rawQuery(
      "SELECT b.id, b.title, "
      '(SELECT COUNT(*) FROM cards c WHERE c.board_id = b.id '
      'AND c.archived = 0) AS cnt '
      "FROM boards b WHERE b.title LIKE ? ESCAPE '\\' "
      'ORDER BY b.position, b.id LIMIT ?',
      [_likePattern(keyword), limit],
    );
    return rows
        .map((r) => PaletteBoardHit(
              id: (r['id'] as num).toInt(),
              title: (r['title'] as String?) ?? '',
              cardCount: (r['cnt'] as num?)?.toInt() ?? 0,
            ))
        .toList();
  }

  /// 全量重建 FTS 索引（设置页「重建索引」与 v5 后台回填共用）。
  /// 返回索引的卡片数；FTS 不可用或失败时返回 0 并降级为 LIKE。
  Future<int> rebuildSearchIndex() async {
    final db = await _databaseOrNull();
    if (db == null || !_ftsSupported) return 0;
    try {
      var count = 0;
      await db.transaction((txn) async {
        await txn.execute('DELETE FROM card_fts');
        final cards = await txn.rawQuery(
          'SELECT id, board_id, title, description FROM cards',
        );
        final comments = await txn.rawQuery(
          "SELECT card_id, group_concat(message, ' ') AS msgs "
          'FROM comments GROUP BY card_id',
        );
        final commentsByCard = <int, String>{
          for (final r in comments)
            (r['card_id'] as num).toInt(): (r['msgs'] as String?) ?? '',
        };
        final batch = txn.batch();
        for (final c in cards) {
          final id = (c['id'] as num).toInt();
          batch.rawInsert(
            'INSERT INTO card_fts '
            '(rowid, title, body, comments, card_id, board_id) '
            'VALUES (?, ?, ?, ?, ?, ?)',
            [
              id,
              _ftsText(c['title'] as String? ?? ''),
              _ftsText(c['description'] as String? ?? ''),
              _ftsText(commentsByCard[id] ?? ''),
              id,
              (c['board_id'] as num).toInt(),
            ],
          );
        }
        await batch.commit(noResult: true);
        count = cards.length;
        await _writeMeta(txn, _ftsBackfilledKey, '1');
      });
      return count;
    } catch (_) {
      // 重建过程中发现这台设备其实跑不了 FTS：本进程后续直接走 LIKE。
      _ftsSupported = false;
      return 0;
    }
  }

  /// 老库升级到 v5 后，第一次搜索前一次性回填；用 meta 标记 + Future 去重。
  Future<void> ensureSearchBackfilled() async {
    if (!_ftsSupported) return;
    final db = await _databaseOrNull();
    if (db == null) return;
    final done = await _readMeta(db, _ftsBackfilledKey);
    if (done == '1') return;
    return _ftsBackfillFuture ??= rebuildSearchIndex();
  }

  /// 最近打开（LRU，最多 10 条），按当前账号 / 本机空间分库。
  Future<List<RecentEntry>> readRecentPalette() async {
    final db = await _databaseOrNull();
    if (db == null) return const [];
    final raw = await _readMeta(db, _recentPaletteKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .whereType<Map>()
          .map((e) => RecentEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> pushRecentPalette(RecentEntry entry) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    final current = await readRecentPalette();
    final next = [
      entry,
      ...current.where((e) => e.dedupeKey != entry.dedupeKey),
    ].take(10).toList();
    await _writeMeta(
      db,
      _recentPaletteKey,
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> clearRecentPalette() async {
    final db = await _databaseOrNull();
    if (db == null) return;
    await _writeMeta(db, _recentPaletteKey, '[]');
  }

  // --- 卡片评论 ---

  Future<CachedComments?> readComments(int cardId) async {
    final db = await _databaseOrNull();
    if (db == null) return null;
    final sync = await db.rawQuery(
      'SELECT fetched_at FROM comment_sync WHERE card_id = ?',
      [cardId],
    );
    if (sync.isEmpty) return null;
    final rows = await db.rawQuery(
      'SELECT json FROM comments WHERE card_id = ? ORDER BY position, id',
      [cardId],
    );
    return CachedComments(
      comments: rows
          .map((row) => DeckComment.fromJson(
                jsonDecode(row['json'] as String) as Map<String, dynamic>,
                cardId: cardId,
              ))
          .toList(),
      fetchedAt: _dateOf(sync.first['fetched_at'] as String?),
    );
  }

  Future<void> writeComments(
    int cardId,
    List<DeckComment> comments, {
    DateTime? fetchedAt,
  }) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    final stamp = (fetchedAt ?? DateTime.now()).toIso8601String();
    await db.transaction((txn) async {
      await txn.execute('DELETE FROM comments WHERE card_id = ?', [cardId]);
      for (var i = 0; i < comments.length; i++) {
        final comment = comments[i];
        await txn.rawInsert(
          'INSERT OR REPLACE INTO comments '
          '(card_id, id, position, message, created_at, json) '
          'VALUES (?, ?, ?, ?, ?, ?)',
          [
            cardId,
            comment.id,
            i,
            comment.message,
            comment.createdAt?.toIso8601String() ?? '',
            jsonEncode(comment.toJson()),
          ],
        );
      }
      await txn.rawInsert(
        'INSERT OR REPLACE INTO comment_sync (card_id, fetched_at) '
        'VALUES (?, ?)',
        [cardId, stamp],
      );
      if (_ftsSupported) {
        // FTS 行没有局部 UPDATE：删旧行再插，标题/描述从 cards 取，
        // 评论直接用本次入参，避免再回表拼 message。
        final cardRows = await txn.rawQuery(
          'SELECT title, description, board_id FROM cards '
          'WHERE id = ? LIMIT 1',
          [cardId],
        );
        if (cardRows.isNotEmpty) {
          final r = cardRows.first;
          await txn.execute('DELETE FROM card_fts WHERE rowid = ?', [cardId]);
          await txn.rawInsert(
            'INSERT INTO card_fts '
            '(rowid, title, body, comments, card_id, board_id) '
            'VALUES (?, ?, ?, ?, ?, ?)',
            [
              cardId,
              _ftsText(r['title'] as String? ?? ''),
              _ftsText(r['description'] as String? ?? ''),
              _ftsText(comments.map((c) => c.message).join(' ')),
              cardId,
              (r['board_id'] as num).toInt(),
            ],
          );
        }
      }
    });
  }

  // --- 离线操作队列 ---

  /// 同步详情里给用户看的一句话。
  ///
  /// [PendingOp.describe] 只按资源类型给出「更新卡片」这类泛化说法；这里再查
  /// 一步请求体和本地摊平表，尽量带上卡片名 / 目标列名。名字查不到就安静退回
  /// 泛化文案，绝不把数字 id 露给用户。仅在打开同步详情时按需调用，不参与
  /// 启动和重放。
  Future<String> describeOp(PendingOp op) async {
    final s = DeckStrings.current;
    if (op.path.endsWith('/comments')) return op.describe;

    final isMove = op.path.contains('/reorder') || op.path.contains('/move');
    var action = op.describe;
    if (isMove && op.path.contains('/cards')) action = s.opMoveCard;

    var label = action;
    var title = op.body?['title'] as String?;
    if (title == null || title.trim().isEmpty) {
      final cardId = _cardIdInPath(op.path);
      if (cardId != null) title = await _lookupTitle('cards', cardId);
    }
    if (title != null && title.trim().isNotEmpty) {
      label = s.opTitled(action, title.trim());
    }

    if (isMove) {
      final stackId = _targetStackInMovePath(op.path);
      if (stackId != null) {
        final target = await _lookupTitle('stacks', stackId);
        if (target != null && target.isNotEmpty) {
          label = s.opToTarget(label, target);
        }
      }
    }
    return label;
  }

  Future<String?> _lookupTitle(String table, int id) async {
    final db = await _databaseOrNull();
    if (db == null) return null;
    // [table] 只来自本文件硬编码的 'cards' / 'stacks'，不接受外部输入。
    final rows = await db.rawQuery(
      'SELECT title FROM $table WHERE id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    final title = rows.first['title'] as String?;
    return (title == null || title.trim().isEmpty) ? null : title.trim();
  }

  static int? _cardIdInPath(String path) {
    final match = RegExp(r'/cards/(-?\d+)').firstMatch(path);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static int? _targetStackInMovePath(String path) {
    // 移动 / 排序路由是 /boards/{b}/stacks/{目标列}/cards/{c}/reorder，
    // 路径里第一个 stacks id 就是目标列。
    final match = RegExp(r'/stacks/(-?\d+)/cards').firstMatch(path);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  Future<List<PendingOp>> readQueue() async {
    final db = await _databaseOrNull();
    if (db == null) return const [];
    final rows = await db.rawQuery(
      'SELECT method, path, body, created_at, local_id, ocs, legacy, attempts '
      'FROM pending_ops ORDER BY seq',
    );
    return rows.map((row) {
      final body = row['body'] as String?;
      return PendingOp(
        method: row['method'] as String,
        path: row['path'] as String,
        body: body == null
            ? null
            : Map<String, dynamic>.from(jsonDecode(body) as Map),
        createdAt: _dateOf(row['created_at'] as String?),
        localId: row['local_id'] as int?,
        ocs: (row['ocs'] as int) == 1,
        legacy: (row['legacy'] as int) == 1,
        attempts: (row['attempts'] as int?) ?? 0,
      );
    }).toList();
  }

  Future<void> writeQueue(List<PendingOp> ops) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    await db.transaction((txn) async {
      await txn.execute('DELETE FROM pending_ops');
      for (final op in ops) {
        await _insertOp(txn, op);
      }
    });
  }

  Future<void> _insertOp(DatabaseExecutor db, PendingOp op) async {
    await db.rawInsert(
      'INSERT INTO pending_ops '
      '(method, path, body, created_at, local_id, ocs, legacy, attempts) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        op.method,
        op.path,
        op.body == null ? null : jsonEncode(op.body),
        op.createdAt.toIso8601String(),
        op.localId,
        op.ocs ? 1 : 0,
        op.legacy ? 1 : 0,
        op.attempts,
      ],
    );
  }

  Future<int> enqueue(PendingOp op) async {
    final db = await _databaseOrNull();
    if (db == null) return 0;
    await _insertOp(db, op);
    final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM pending_ops');
    return (rows.first['n'] as int?) ?? 0;
  }

  /// 找到「离线新建了某个临时对象」的那条排队请求。
  Future<PendingOp?> findQueuedCreate(int localId) async {
    final db = await _databaseOrNull();
    if (db == null) return null;
    final rows = await db.rawQuery(
      'SELECT method, path, body, created_at, local_id, ocs, legacy '
      'FROM pending_ops WHERE local_id = ? ORDER BY seq LIMIT 1',
      [localId],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final body = row['body'] as String?;
    return PendingOp(
      method: row['method'] as String,
      path: row['path'] as String,
      body: body == null
          ? null
          : Map<String, dynamic>.from(jsonDecode(body) as Map),
      createdAt: _dateOf(row['created_at'] as String?),
      localId: row['local_id'] as int?,
      ocs: (row['ocs'] as int) == 1,
      legacy: (row['legacy'] as int) == 1,
    );
  }

  /// 还没推上去的新建又被改了：直接改那条 POST，而不是再排一条指向临时 id 的请求。
  Future<void> updateQueuedCreate(
    int localId, {
    String? path,
    Map<String, dynamic>? body,
  }) async {
    if (path == null && body == null) return;
    final db = await _databaseOrNull();
    if (db == null) return;
    final sets = <String>[];
    final args = <Object?>[];
    if (path != null) {
      sets.add('path = ?');
      args.add(path);
    }
    if (body != null) {
      sets.add('body = ?');
      args.add(jsonEncode(body));
    }
    args.add(localId);
    await db.execute(
      'UPDATE pending_ops SET ${sets.join(', ')} WHERE local_id = ?',
      args,
    );
  }

  /// 还没推上去的新建又被删了：把那条 POST 撤掉即可，服务器上从没存在过。
  Future<void> dropQueuedCreate(int localId) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    await db.execute('DELETE FROM pending_ops WHERE local_id = ?', [localId]);
  }

  Future<List<FailedOp>> readFailedOps() async {
    final db = await _databaseOrNull();
    if (db == null) return const [];
    final rows = await db.rawQuery(
      'SELECT seq, method, path, body, created_at, local_id, ocs, legacy, '
      'message, failed_at FROM failed_ops ORDER BY seq',
    );
    return rows.map((row) {
      final body = row['body'] as String?;
      return FailedOp(
        seq: row['seq'] as int,
        op: PendingOp(
          method: row['method'] as String,
          path: row['path'] as String,
          body: body == null
              ? null
              : Map<String, dynamic>.from(jsonDecode(body) as Map),
          createdAt: _dateOf(row['created_at'] as String?),
          localId: row['local_id'] as int?,
          ocs: (row['ocs'] as int) == 1,
          legacy: (row['legacy'] as int) == 1,
        ),
        message: row['message'] as String? ?? '',
        failedAt: _dateOf(row['failed_at'] as String?),
      );
    }).toList();
  }

  /// 记一条被服务器拒绝的写操作（同一份请求重复失败就更新原因，不堆重复行）。
  Future<void> addFailedOp(PendingOp op, String message) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    final stamp = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      final existing = await txn.rawQuery(
        'SELECT seq FROM failed_ops WHERE method = ? AND path = ? LIMIT 1',
        [op.method, op.path],
      );
      if (existing.isNotEmpty) {
        await txn.rawUpdate(
          'UPDATE failed_ops SET message = ?, failed_at = ?, body = ? '
          'WHERE seq = ?',
          [
            message,
            stamp,
            op.body == null ? null : jsonEncode(op.body),
            existing.first['seq'] as int
          ],
        );
        return;
      }
      await txn.rawInsert(
        'INSERT INTO failed_ops '
        '(method, path, body, created_at, local_id, ocs, legacy, message, '
        'failed_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          op.method,
          op.path,
          op.body == null ? null : jsonEncode(op.body),
          op.createdAt.toIso8601String(),
          op.localId,
          op.ocs ? 1 : 0,
          op.legacy ? 1 : 0,
          message,
          stamp,
        ],
      );
    });
  }

  Future<void> deleteFailedOp(int seq) async {
    final db = await _databaseOrNull();
    if (db == null) return;
    await db.execute('DELETE FROM failed_ops WHERE seq = ?', [seq]);
  }

  Future<void> clearFailedOps() async {
    final db = await _databaseOrNull();
    if (db == null) return;
    await db.execute('DELETE FROM failed_ops');
  }

  Future<void> clearQueue() async {
    final db = await _databaseOrNull();
    if (db == null) return;
    await db.execute('DELETE FROM pending_ops');
  }

  /// 切账号 / 退出登录时清干净这个账号的副本。
  Future<void> wipe() async {
    await close();
    final dir = await _dir();
    if (await dir.exists()) await dir.delete(recursive: true);
    _root = null;
  }

  /// 释放连接（切账号、测试收尾、迁移前都要调）。
  Future<void> close() async {
    _closed = true;
    final db = _db;
    _db = null;
    _opening = null;
    await db?.close();
  }
}

/// 把 v4 及更早的 JSON 缓存文件搬进 SQLite 库。
///
/// 只看文件、不看配置，所以可以直接对着一个账号目录跑；每个文件导入成功
/// 后改名成 `<名字>.bak` 留一手（用户断网时队列里可能还有真实改动，不能删）。
///
/// 返回没能导入的文件说明，交给迁移链拼进警告里。
Future<List<String>> importLegacyJsonCache(Directory dir) async {
  final warnings = <String>[];
  if (!await dir.exists()) return warnings;

  final store = LocalStore(accountId: dir.path, root: dir);
  try {
    final boardsFile = File('${dir.path}/boards.json');
    if (await _exists(boardsFile) && !await _retired(boardsFile)) {
      try {
        final json = jsonDecode(await boardsFile.readAsString());
        final raw = json is Map ? json['boards'] : null;
        if (raw is List) {
          final boards = raw
              .whereType<Map>()
              .map((e) => DeckBoard.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          await store.writeBoards(
            boards,
            fetchedAt: DateTime.tryParse('${json['fetchedAt']}'),
          );
        }
        await _retire(boardsFile);
      } catch (e) {
        warnings.add('boards.json：$e');
      }
    }

    final entries = await dir.list().toList();
    for (final entry in entries) {
      if (entry is! File) continue;
      final name = entry.uri.pathSegments.last;
      final boardMatch = RegExp(r'^board-(\d+)\.json$').firstMatch(name);
      if (boardMatch != null && !await _retired(entry)) {
        try {
          final json = jsonDecode(await entry.readAsString());
          final raw = json is Map ? json['board'] : null;
          if (raw is Map) {
            await store.writeBoard(
              DeckBoard.fromJson(Map<String, dynamic>.from(raw)),
              fetchedAt: DateTime.tryParse('${json['fetchedAt']}'),
            );
          }
          await _retire(entry);
        } catch (e) {
          warnings.add('$name：$e');
        }
        continue;
      }
      final commentsMatch = RegExp(r'^comments-(\d+)\.json$').firstMatch(name);
      if (commentsMatch != null && !await _retired(entry)) {
        final cardId = int.parse(commentsMatch.group(1)!);
        try {
          final json = jsonDecode(await entry.readAsString());
          final raw = json is Map ? json['comments'] : null;
          if (raw is List) {
            final comments = raw
                .whereType<Map>()
                .map((e) => DeckComment.fromJson(
                      Map<String, dynamic>.from(e),
                      cardId: cardId,
                    ))
                .toList();
            await store.writeComments(
              cardId,
              comments,
              fetchedAt: DateTime.tryParse('${json['fetchedAt']}'),
            );
          }
          await _retire(entry);
        } catch (e) {
          warnings.add('$name：$e');
        }
        continue;
      }
      if (name == 'queue.json' && !await _retired(entry)) {
        try {
          final json = jsonDecode(await entry.readAsString());
          final raw = json is Map ? json['ops'] : null;
          if (raw is List) {
            final ops = raw
                .whereType<Map>()
                .map((e) => PendingOp.fromJson(Map<String, dynamic>.from(e)))
                .toList();
            await store.writeQueue(ops);
          }
          await _retire(entry);
        } catch (e) {
          warnings.add('queue.json：$e');
        }
      }
    }
  } finally {
    await store.close();
  }
  return warnings;
}

Future<bool> _exists(File file) async => file.exists();

Future<bool> _retired(File file) async => File('${file.path}.bak').exists();

/// 导入完就改名，别让下次启动重复导入；文件本身留着，出问题还能人工捞。
Future<void> _retire(File file) async {
  try {
    await file.rename('${file.path}.bak');
  } catch (_) {
    // 改不了名（只读目录等）就留着，下次启动会因为 .bak 不存在再导一次——
    // 导入是 upsert，重复跑不会把数据弄坏。
  }
}
