// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _account = DeckAccount(
  id: 'https://offline.example|ianzhi',
  baseUrl: 'http://127.0.0.1:9',
  username: 'ianzhi',
  appPassword: 'secret',
);

/// 一列 400 张卡：足够多，屏幕里绝不可能全放下。
DeckBoard _bigBoard() {
  const stackId = 11;
  return DeckBoard(
    id: 7,
    title: '大看板',
    stacks: [
      DeckStack(
        id: stackId,
        title: '待办',
        boardId: 7,
        order: 1,
        cards: [
          for (var i = 0; i < 400; i++)
            DeckCard(
              id: 1000 + i,
              stackId: stackId,
              title: '卡片 $i',
              description: '',
              type: 'plain',
              order: i,
              lastModified: 1,
              archived: false,
            ),
        ],
      ),
    ],
  );
}

void main() {
  late Directory dir;
  late LocalStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-lazy');
    store = LocalStore(accountId: _account.id, root: dir);
  });

  tearDown(() async {
    await store.close();
    // sqflite 的后台 isolate 收尾比这行代码慢一步：删临时目录偶尔会撞上刚写回的
    // -wal/-shm，报「目录非空」。删不掉就留给系统清 /tmp，不该算用例失败。
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // 忽略
    }
  });

  testWidgets('一列 400 张卡只真正构建屏幕内那些', (tester) async {
    final board = _bigBoard();
    final c = ProviderContainer(overrides: [
      settingsProvider.overrideWith(
        (ref) async => const DeckSettings(
          accounts: [_account],
          activeAccountId: 'https://offline.example|ianzhi',
        ),
      ),
      localStoreProvider.overrideWithValue(store),
      boardProvider.overrideWith((ref) async* {
        yield board;
      }),
      currentBoardIdProvider.overrideWith((ref) => 7),
    ]);
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: BoardView())),
    ));
    await tester.pump();

    expect(find.text('卡片 0'), findsOneWidget);
    // 列表末尾那几张不该被建出来。
    expect(find.text('卡片 399'), findsNothing);
    expect(find.text('卡片 300'), findsNothing);

    // 有多少张卡真的进了树的 InkWell（每张卡一个），远小于 400。
    final built = tester.widgetList(find.byType(InkWell)).length;
    expect(built, lessThan(80), reason: '实际构建了 $built 个 InkWell');
  });

  testWidgets('离开多选后卡片仍按需构建', (tester) async {
    final board = _bigBoard();
    final c = ProviderContainer(overrides: [
      settingsProvider.overrideWith(
        (ref) async => const DeckSettings(
          accounts: [_account],
          activeAccountId: 'https://offline.example|ianzhi',
        ),
      ),
      localStoreProvider.overrideWithValue(store),
      boardProvider.overrideWith((ref) async* {
        yield board;
      }),
      currentBoardIdProvider.overrideWith((ref) => 7),
      // 卡片右下角要画负责人头像，这里不联网，直接给空成员表。
      boardParticipantsProvider(7).overrideWith((ref) async => const []),
    ]);
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: BoardView())),
    ));
    await tester.pump();

    // 勾上第一张卡，进入多选模式；再取消，虚影/勾选都不该把整列拉起来。
    c.read(selectedCardsProvider.notifier).state = {1000};
    await tester.pump();
    c.read(selectedCardsProvider.notifier).state = const {};
    await tester.pump();

    expect(find.text('卡片 399'), findsNothing);
    expect(find.byType(IconBtn), findsWidgets);
  });

  test('activeCards / activeCardCount 命中缓存，不再每次排序', () {
    final board = _bigBoard();
    final stack = board.stacks.first;
    // identical：同一份模型问两次必须拿到同一个列表，否则说明还在重复算。
    expect(identical(stack.activeCards, stack.activeCards), isTrue);
    expect(board.activeCardCount, 400);
    expect(identical(board.activeStacks, board.activeStacks), isTrue);
    expect(identical(stack.activeCards, _bigBoard().stacks.first.activeCards),
        isFalse,
        reason: '不同实例不该共享缓存');
  });
}
