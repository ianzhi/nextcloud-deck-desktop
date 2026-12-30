// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'dart:math';

import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'app_paths.dart';

/// 番茄钟的一个阶段类型。
///
/// 用字符串而不是枚举序号落库：以后插入新阶段时，老版本读到不认识的值
/// 也不会因为下标错位而解析错行。
class PomoKind {
  static const focus = 'focus';
  static const shortBreak = 'short_break';
  static const longBreak = 'long_break';
}

/// 一条专注记录的结束方式。
class PomoStatus {
  /// 自然走完整个时长。
  static const completed = 'completed';

  /// 用户主动跳过（没走完）。
  static const skipped = 'skipped';

  /// 用户手动停止 / 重置。
  static const stopped = 'stopped';
}

/// 关联卡片的快照。
///
/// 只在开始专注时把标题、所属看板/列名抄一份到记录里：番茄钟不调用任何
/// 卡片写接口，卡片之后被改名、删除、移走都不影响已经产生的历史统计。
class PomoCardRef {
  const PomoCardRef({
    required this.cardId,
    required this.cardTitle,
    this.boardId,
    this.stackId,
    this.boardName,
    this.stackName,
  });

  final int cardId;
  final String cardTitle;
  final int? boardId;
  final int? stackId;
  final String? boardName;
  final String? stackName;

  Map<String, Object?> toRuntimeJson() => {
        'cardId': cardId,
        'cardTitle': cardTitle,
        'boardId': boardId,
        'stackId': stackId,
        'boardName': boardName,
        'stackName': stackName,
      };

  static PomoCardRef? fromRuntimeJson(Map<String, dynamic>? json) {
    if (json == null) return null;
    final id = (json['cardId'] as num?)?.toInt();
    final title = json['cardTitle'] as String?;
    if (id == null || title == null || title.isEmpty) return null;
    return PomoCardRef(
      cardId: id,
      cardTitle: title,
      boardId: (json['boardId'] as num?)?.toInt(),
      stackId: (json['stackId'] as num?)?.toInt(),
      boardName: json['boardName'] as String?,
      stackName: json['stackName'] as String?,
    );
  }
}

/// 一条番茄钟历史记录（专注或休息阶段）。
///
/// 时间一律存 UTC 毫秒时间戳；按本地日期聚合时再转本地时区。
class PomodoroSession {
  const PomodoroSession({
    required this.id,
    required this.accountKey,
    required this.kind,
    required this.plannedSeconds,
    required this.actualSeconds,
    required this.status,
    required this.startedAt,
    required this.deviceId,
    required this.createdAt,
    required this.updatedAt,
    this.endedAt,
    this.pomodoroIndex = 0,
    this.card,
    this.deleted = false,
    this.dirty = true,
  });

  final String id;

  /// 产生这条记录时登录的账号（`baseUrl|username`）。统计按它隔离；
  /// 计时中途切账号，记录仍归开始时的账号。
  final String accountKey;
  final String kind;
  final int plannedSeconds;
  final int actualSeconds;
  final String status;
  final int startedAt;
  final int? endedAt;

  /// 这是本轮循环里的第几个专注番茄（从 1 开始）。
  final int pomodoroIndex;
  final PomoCardRef? card;
  final String deviceId;
  final int createdAt;
  final int updatedAt;

  /// 软删除墓碑：多端同步时把删除传播出去。
  final bool deleted;

  /// 本机有改动、还没同步到 WebDAV。
  final bool dirty;

  bool get isCompletedFocus =>
      kind == PomoKind.focus && status == PomoStatus.completed && !deleted;

  Map<String, Object?> toRow() => {
        'id': id,
        'account_key': accountKey,
        'kind': kind,
        'planned_seconds': plannedSeconds,
        'actual_seconds': actualSeconds,
        'status': status,
        'started_at': startedAt,
        'ended_at': endedAt,
        'pomodoro_index': pomodoroIndex,
        'board_id': card?.boardId,
        'stack_id': card?.stackId,
        'card_id': card?.cardId,
        'card_title': card?.cardTitle,
        'board_name': card?.boardName,
        'stack_name': card?.stackName,
        'device_id': deviceId,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'deleted': deleted ? 1 : 0,
        'dirty': dirty ? 1 : 0,
      };

  /// WebDAV JSONL 分片里的一行。字段名用短名，文件是给人排障也能看的。
  Map<String, Object?> toJsonl() => {
        'id': id,
        'account': accountKey,
        'kind': kind,
        'planned': plannedSeconds,
        'actual': actualSeconds,
        'status': status,
        'start': startedAt,
        'end': endedAt,
        'index': pomodoroIndex,
        'boardId': card?.boardId,
        'stackId': card?.stackId,
        'cardId': card?.cardId,
        'cardTitle': card?.cardTitle,
        'boardName': card?.boardName,
        'stackName': card?.stackName,
        'device': deviceId,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'deleted': deleted,
      };

  factory PomodoroSession.fromRow(Map<String, Object?> row) {
    final cardId = (row['card_id'] as num?)?.toInt();
    final cardTitle = row['card_title'] as String?;
    PomoCardRef? card;
    if (cardId != null && cardTitle != null) {
      card = PomoCardRef(
        cardId: cardId,
        cardTitle: cardTitle,
        boardId: (row['board_id'] as num?)?.toInt(),
        stackId: (row['stack_id'] as num?)?.toInt(),
        boardName: row['board_name'] as String?,
        stackName: row['stack_name'] as String?,
      );
    }
    return PomodoroSession(
      id: row['id'] as String,
      accountKey: (row['account_key'] as String?) ?? '',
      kind: row['kind'] as String,
      plannedSeconds: (row['planned_seconds'] as num).toInt(),
      actualSeconds: (row['actual_seconds'] as num).toInt(),
      status: row['status'] as String,
      startedAt: (row['started_at'] as num).toInt(),
      endedAt: (row['ended_at'] as num?)?.toInt(),
      pomodoroIndex: (row['pomodoro_index'] as num?)?.toInt() ?? 0,
      card: card,
      deviceId: (row['device_id'] as String?) ?? '',
      createdAt: (row['created_at'] as num).toInt(),
      updatedAt: (row['updated_at'] as num).toInt(),
      deleted: ((row['deleted'] as num?)?.toInt() ?? 0) != 0,
      dirty: ((row['dirty'] as num?)?.toInt() ?? 1) != 0,
    );
  }

  factory PomodoroSession.fromJsonl(Map<String, dynamic> json) {
    final cardId = (json['cardId'] as num?)?.toInt();
    final cardTitle = json['cardTitle'] as String?;
    PomoCardRef? card;
    if (cardId != null && cardTitle != null) {
      card = PomoCardRef(
        cardId: cardId,
        cardTitle: cardTitle,
        boardId: (json['boardId'] as num?)?.toInt(),
        stackId: (json['stackId'] as num?)?.toInt(),
        boardName: json['boardName'] as String?,
        stackName: json['stackName'] as String?,
      );
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    return PomodoroSession(
      id: json['id'] as String,
      accountKey: (json['account'] as String?) ?? '',
      kind: json['kind'] as String? ?? PomoKind.focus,
      plannedSeconds: (json['planned'] as num?)?.toInt() ?? 0,
      actualSeconds: (json['actual'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? PomoStatus.completed,
      startedAt: (json['start'] as num?)?.toInt() ?? now,
      endedAt: (json['end'] as num?)?.toInt(),
      pomodoroIndex: (json['index'] as num?)?.toInt() ?? 0,
      card: card,
      deviceId: (json['device'] as String?) ?? '',
      createdAt: (json['createdAt'] as num?)?.toInt() ?? now,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? now,
      deleted: json['deleted'] == true,
      // 从远端拉来的行不再标记为待上传。
      dirty: false,
    );
  }

  PomodoroSession copyWith({
    int? actualSeconds,
    int? endedAt,
    String? status,
    bool? deleted,
    bool? dirty,
    int? updatedAt,
  }) =>
      PomodoroSession(
        id: id,
        accountKey: accountKey,
        kind: kind,
        plannedSeconds: plannedSeconds,
        actualSeconds: actualSeconds ?? this.actualSeconds,
        status: status ?? this.status,
        startedAt: startedAt,
        endedAt: endedAt ?? this.endedAt,
        pomodoroIndex: pomodoroIndex,
        card: card,
        deviceId: deviceId,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
        dirty: dirty ?? this.dirty,
      );
}

/// 番茄钟自己的库。
///
/// 刻意和看板的 `cache.db` 分开：那里是可重建的缓存 + 离线写队列，清缓存、
/// 看板 schema 迁移、退出账号都不该动用户的专注历史。本库是设备级单文件，
/// 多账号用 `account_key` 列隔离，切账号不换库文件。
class PomodoroStore {
  PomodoroStore({Directory? root, DatabaseFactory? factory})
      : _root = root,
        _factoryOverride = factory;

  static const String databaseFile = 'pomodoro.db';
  static const int schemaVersion = 1;

  final Directory? _root;
  final DatabaseFactory? _factoryOverride;
  Database? _db;
  Future<Database>? _opening;

  static String newId(String deviceId) {
    final rnd = Random.secure();
    final rand = List<int>.generate(8, (_) => rnd.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '$deviceId-${DateTime.now().microsecondsSinceEpoch}-$rand';
  }

  DatabaseFactory get _factory {
    final override = _factoryOverride;
    if (override != null) return override;
    if (Platform.isAndroid || Platform.isIOS) return databaseFactory;
    ffi.sqfliteFfiInit();
    return ffi.databaseFactoryFfi;
  }

  Future<Directory> _dir() async {
    final root = _root;
    if (root != null) {
      await root.create(recursive: true);
      return root;
    }
    final base = await AppPaths.support();
    final dir = Directory('${base.path}/pomodoro');
    await dir.create(recursive: true);
    return dir;
  }

  Future<Database> database() {
    final existing = _db;
    if (existing != null) return Future.value(existing);
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    try {
      final dir = await _dir();
      final db = await _factory.openDatabase(
        '${dir.path}/$databaseFile',
        options: OpenDatabaseOptions(
          version: schemaVersion,
          onConfigure: (db) async {
            await db.rawQuery('PRAGMA journal_mode = WAL');
            await db.execute('PRAGMA synchronous = NORMAL');
          },
          onCreate: (db, _) async {
            final batch = db.batch();
            for (final sql in _schema) {
              batch.execute(sql);
            }
            await batch.commit(noResult: true);
          },
        ),
      );
      _db = db;
      return db;
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  static const List<String> _schema = [
    '''
      CREATE TABLE IF NOT EXISTS focus_sessions (
        id               TEXT PRIMARY KEY,
        account_key      TEXT NOT NULL DEFAULT '',
        kind             TEXT NOT NULL,
        planned_seconds  INTEGER NOT NULL,
        actual_seconds   INTEGER NOT NULL,
        status           TEXT NOT NULL,
        started_at       INTEGER NOT NULL,
        ended_at         INTEGER,
        pomodoro_index   INTEGER NOT NULL DEFAULT 0,
        board_id         INTEGER,
        stack_id         INTEGER,
        card_id          INTEGER,
        card_title       TEXT,
        board_name       TEXT,
        stack_name       TEXT,
        device_id        TEXT NOT NULL DEFAULT '',
        created_at       INTEGER NOT NULL,
        updated_at       INTEGER NOT NULL,
        deleted          INTEGER NOT NULL DEFAULT 0,
        dirty            INTEGER NOT NULL DEFAULT 1
      )''',
    'CREATE INDEX IF NOT EXISTS idx_fs_account_started '
        'ON focus_sessions (account_key, started_at)',
    'CREATE INDEX IF NOT EXISTS idx_fs_card ON focus_sessions (card_id)',
    'CREATE INDEX IF NOT EXISTS idx_fs_dirty ON focus_sessions (dirty)',
    '''
      CREATE TABLE IF NOT EXISTS pomodoro_meta (
        key   TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )''',
    '''
      CREATE TABLE IF NOT EXISTS sync_files (
        path          TEXT PRIMARY KEY,
        etag          TEXT NOT NULL DEFAULT '',
        downloaded_at INTEGER NOT NULL DEFAULT 0
      )''',
  ];

  // ------------------------------------------------------------ 记录读写

  /// 插入或按主键整体替换。多端合并、重传都走这里，UUID 相同不会产生重复行。
  Future<void> upsertSession(PomodoroSession session) async {
    final db = await database();
    await db.insert(
      'focus_sessions',
      session.toRow(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// 某账号在 [from, to) 时间区间内开始的记录，按开始时间升序。
  Future<List<PomodoroSession>> sessionsBetween(
    String accountKey,
    DateTime from,
    DateTime to, {
    bool includeDeleted = false,
  }) async {
    final db = await database();
    final rows = await db.query(
      'focus_sessions',
      where: 'account_key = ? AND started_at >= ? AND started_at < ?'
          '${includeDeleted ? '' : ' AND deleted = 0'}',
      whereArgs: [
        accountKey,
        from.toUtc().millisecondsSinceEpoch,
        to.toUtc().millisecondsSinceEpoch,
      ],
      orderBy: 'started_at ASC',
    );
    return rows.map(PomodoroSession.fromRow).toList();
  }

  /// 某账号全部记录（统计「全部」范围用），按开始时间升序。
  /// [includeDeleted] 为 true 时连墓碑一起返回（同步上传删除用）。
  Future<List<PomodoroSession>> allSessions(
    String accountKey, {
    bool includeDeleted = false,
  }) async {
    final db = await database();
    final rows = await db.query(
      'focus_sessions',
      where: includeDeleted
          ? 'account_key = ?'
          : 'account_key = ? AND deleted = 0',
      whereArgs: [accountKey],
      orderBy: 'started_at ASC',
    );
    return rows.map(PomodoroSession.fromRow).toList();
  }

  /// 全部记录的 id → updatedAt，同步合并时做最后写入获胜比较。
  Future<Map<String, int>> updatedAtMap(String accountKey) async {
    final db = await database();
    final rows = await db.query(
      'focus_sessions',
      columns: ['id', 'updated_at'],
      where: 'account_key = ?',
      whereArgs: [accountKey],
    );
    return {
      for (final r in rows) r['id'] as String: (r['updated_at'] as num).toInt(),
    };
  }

  Future<List<PomodoroSession>> dirtySessions() async {
    final db = await database();
    final rows = await db.query(
      'focus_sessions',
      where: 'dirty = 1',
      orderBy: 'updated_at ASC',
    );
    return rows.map(PomodoroSession.fromRow).toList();
  }

  Future<void> markSynced(Iterable<String> ids) async {
    if (ids.isEmpty) return;
    final db = await database();
    final batch = db.batch();
    for (final id in ids) {
      batch.update(
        'focus_sessions',
        {'dirty': 0},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
    await batch.commit(noResult: true);
  }

  /// 清除某账号的本机记录（设置页「清除本机记录」）。
  ///
  /// 这是物理删除：用户明确要清的是本机历史；远端副本是否一并删除由同步
  /// 层的独立操作负责，不在这个方法里悄悄删网盘文件。
  Future<void> clearLocal(String accountKey) async {
    final db = await database();
    await db.delete(
      'focus_sessions',
      where: 'account_key = ?',
      whereArgs: [accountKey],
    );
  }

  // ------------------------------------------------------------ KV / 游标

  Future<String?> readMeta(String key) async {
    final db = await database();
    final rows = await db.query(
      'pomodoro_meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> writeMeta(String key, String value) async {
    final db = await database();
    await db.insert(
      'pomodoro_meta',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteMeta(String key) async {
    final db = await database();
    await db.delete('pomodoro_meta', where: 'key = ?', whereArgs: [key]);
  }

  Future<String?> fileEtag(String path) async {
    final db = await database();
    final rows = await db.query(
      'sync_files',
      columns: ['etag'],
      where: 'path = ?',
      whereArgs: [path],
    );
    if (rows.isEmpty) return null;
    return rows.first['etag'] as String?;
  }

  Future<void> writeFileCursor(String path, String etag, int downloadedAt) async {
    final db = await database();
    await db.insert(
      'sync_files',
      {'path': path, 'etag': etag, 'downloaded_at': downloadedAt},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
    _opening = null;
  }
}
