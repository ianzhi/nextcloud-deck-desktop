// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/conflict_dialog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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
    c.read(conflictsProvider.notifier).add(
          SyncConflict(op: _op(), message: '409 Conflict', at: DateTime.now()),
        );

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
  });

  // 这条不挂 widget：retryConflict 只碰 store 和同步控制器，
  // 放在 testWidgets 里会被假时钟拦住 FFI 后台 isolate 的真实异步，直接卡死。
  test('重试会把被拒绝的请求重新排进队列', () async {
    final c = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(c.dispose);
    c.read(conflictsProvider.notifier).add(
          SyncConflict(op: _op(), message: '409 Conflict', at: DateTime.now()),
        );

    await c
        .read(deckActionsProvider)
        .retryConflict(c.read(conflictsProvider).first);

    final ops = await store.readQueue();
    expect(ops, hasLength(1));
    expect(ops.single.path, '/boards/2/stacks/21/cards/201');
    expect(c.read(conflictsProvider), isEmpty);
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
              count: count,
              onOpen: () => showSyncConflicts(context, ref),
            ),
        ],
      ),
    );
  }
}
