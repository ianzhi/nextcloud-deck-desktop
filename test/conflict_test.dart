// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/sync/conflict_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

PendingOp _op() => PendingOp(
      method: 'PUT',
      path: '/boards/2/stacks/21/cards/201',
      body: const {'title': '本地改过的标题'},
      createdAt: DateTime(2026, 12, 21),
    );

void main() {
  late Directory dir;
  late LocalStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-conflict');
    store = LocalStore(accountId: 'conflict', root: dir);
  });

  tearDown(() async {
    await store.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  testWidgets('未能同步的改动能打开详情并丢弃', (tester) async {
    final c = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(c.dispose);
    // 先让控制器把库读一遍，再记一条失败（record 会落盘）。
    // 写库走 FFI 后台 isolate，必须在 runAsync 里等它，否则假时钟永远等不到。
    await tester.runAsync(
        () => c.read(conflictsProvider.notifier).record(_op(), '409 Conflict'));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: _ConflictsHarness()),
    ));

    await tester.pump();
    expect(find.text('1 条改动没能同步'), findsOneWidget);

    await tester.tap(find.text('1 条改动没能同步'));
    await tester.pumpAndSettle();

    // 弹窗里能看清改的是哪一块，以及服务器为什么拒绝。
    expect(find.text('409 Conflict'), findsOneWidget);
    await tester.tap(find.text('丢弃'));
    await tester.pumpAndSettle();

    expect(c.read(conflictsProvider), isEmpty);
    expect(find.text('1 条改动没能同步'), findsNothing);
    // 丢弃也要真的从库里删掉，否则下次启动又冒出来。
    final left = await tester.runAsync(store.readFailedOps);
    expect(left, isEmpty);
  });

  // 这条不挂 widget：retryConflict 只碰 store 和同步控制器，
  // 放在 testWidgets 里会被假时钟拦住 FFI 后台 isolate 的真实异步，直接卡死。
  test('重试会把被拒绝的请求重新排进队列', () async {
    final c = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(c.dispose);
    await c.read(conflictsProvider.notifier).record(_op(), '409 Conflict');

    await c
        .read(deckActionsProvider)
        .retryConflict(c.read(conflictsProvider).first);

    final ops = await store.readQueue();
    expect(ops, hasLength(1));
    expect(ops.single.path, '/boards/2/stacks/21/cards/201');
    expect(c.read(conflictsProvider), isEmpty);
  });
  test('失败的操作落盘，重启后还能读到', () async {
    final first = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
    ]);
    await first.read(conflictsProvider.notifier).record(_op(), '409 Conflict');
    expect(first.read(conflictsProvider), hasLength(1));
    first.dispose();

    // 模拟下次启动：同一份库、新的容器。
    final second = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(second.dispose);
    // 控制器在构造时异步读库：先把它建出来，再等它读完。
    second.read(conflictsProvider);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final items = second.read(conflictsProvider);
    expect(items, hasLength(1));
    expect(items.single.message, '409 Conflict');
    expect(items.single.op.path, '/boards/2/stacks/21/cards/201');
  });

  test('v1 老库升级到 v2 后能写失败队列', () async {
    // 手搓一个 v1 库（只有最早那批表），再用 LocalStore 打开，走 onUpgrade。
    sqfliteFfiInit();
    final factory = databaseFactoryFfi;
    final path = '${dir.path}/${LocalStore.databaseFile}';
    final legacy = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE pending_ops (seq INTEGER PRIMARY KEY AUTOINCREMENT, '
            'method TEXT NOT NULL, path TEXT NOT NULL, body TEXT, '
            'created_at TEXT NOT NULL, local_id INTEGER, '
            'ocs INTEGER NOT NULL DEFAULT 0, '
            'legacy INTEGER NOT NULL DEFAULT 0)',
          );
        },
      ),
    );
    await legacy.close();

    await store.addFailedOp(_op(), '409 Conflict');
    final ops = await store.readFailedOps();
    expect(ops, hasLength(1));
    expect(ops.single.message, '409 Conflict');
    // 同一份请求再失败一次不该多出一行，只更新原因。
    await store.addFailedOp(_op(), '还是 409');
    final again = await store.readFailedOps();
    expect(again, hasLength(1));
    expect(again.single.message, '还是 409');
  });
}

class _ConflictsHarness extends ConsumerWidget {
  const _ConflictsHarness();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(conflictsProvider).length;
    return Scaffold(
      body: Column(
        children: [
          if (count > 0)
            UnsyncedBar(
              failed: count,
              queued: 0,
              onOpen: () => showSyncConflicts(context, ref),
            ),
        ],
      ),
    );
  }
}
