// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/saved_view_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory dir;
  late String dbPath;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-schema-migration-');
    dbPath = '${dir.path}/${LocalStore.databaseFile}';
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  /// 造一个停在 schema v2 的库：只有老版本的 pending_ops 结构。
  /// [withAttempts] 用来复现「列已经加过、user_version 却还停在 2」的漂移。
  Future<void> seedV2({
    required bool withAttempts,
    int attemptsValue = 0,
  }) async {
    final db = await databaseFactoryFfi.openDatabase(dbPath);
    try {
      await db.execute('PRAGMA user_version = 2');
      await db.execute('''
        CREATE TABLE pending_ops (
          seq        INTEGER PRIMARY KEY AUTOINCREMENT,
          method     TEXT NOT NULL,
          path       TEXT NOT NULL,
          body       TEXT,
          created_at TEXT NOT NULL,
          local_id   INTEGER,
          ocs        INTEGER NOT NULL DEFAULT 0,
          legacy     INTEGER NOT NULL DEFAULT 0
          ${withAttempts ? ', attempts INTEGER NOT NULL DEFAULT 0' : ''}
        )
      ''');
      await db.insert('pending_ops', {
        'method': 'PUT',
        'path': '/boards/1/cards/2',
        'created_at': '2026-01-01T00:00:00.000Z',
        'local_id': 42,
        'ocs': 1,
        'legacy': 0,
        if (withAttempts) 'attempts': attemptsValue,
      });
    } finally {
      await db.close();
    }
  }

  Future<int> readUserVersion() async {
    final db = await databaseFactoryFfi.openDatabase(dbPath);
    try {
      final rows = await db.rawQuery('PRAGMA user_version');
      return (rows.first['user_version'] as int?) ?? 0;
    } finally {
      await db.close();
    }
  }

  Future<List<String>> tableColumns(String table) async {
    final db = await databaseFactoryFfi.openDatabase(dbPath);
    try {
      final rows = await db.rawQuery('PRAGMA table_info($table)');
      return rows.map((r) => r['name'] as String).toList();
    } finally {
      await db.close();
    }
  }

  test('v2 老库升级：补 attempts、建 saved_views，队列数据保留', () async {
    await seedV2(withAttempts: false);
    final store = LocalStore(accountId: 'acc', root: dir);

    // 任意一次读写都会触发开库与迁移。
    final views = await store.readSavedViews(1);
    expect(store.isBroken, isFalse);
    expect(views, isEmpty);

    final ops = await store.readQueue();
    expect(ops, hasLength(1));
    expect(ops.single.path, '/boards/1/cards/2');
    expect(ops.single.attempts, 0);

    final id = await store.insertSavedView(
      SavedViewRecord(
        boardId: 1,
        name: '视图',
        filterJson: '{}',
        viewMode: 'columns',
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
    );
    expect(id > 0, isTrue);
    await store.close();

    expect(await readUserVersion(), LocalStore.schemaVersion);
    expect(await tableColumns('pending_ops'), contains('attempts'));
    expect(await tableColumns('saved_views'), contains('name'));
  });

  test('版本号滞后但 attempts 已存在时不重复加列，自愈到当前版本', () async {
    await seedV2(withAttempts: true, attemptsValue: 3);
    final store = LocalStore(accountId: 'acc', root: dir);

    expect(await store.readSavedViews(1), isEmpty);
    expect(store.isBroken, isFalse);

    final ops = await store.readQueue();
    expect(ops.single.attempts, 3, reason: '已有列里的重试次数不能被默认值覆盖');
    await store.close();

    expect(await readUserVersion(), LocalStore.schemaVersion);
    final pendingColumns = await tableColumns('pending_ops');
    expect(
      pendingColumns.where((c) => c == 'attempts'),
      hasLength(1),
      reason: '不能出现重复的 attempts 列',
    );
  });
}
