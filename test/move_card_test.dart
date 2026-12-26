// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late ProviderContainer container;
  late LocalStore store;

  const account = DeckAccount(
    id: 'https://offline.example|ianzhi',
    baseUrl: 'http://127.0.0.1:9',
    username: 'ianzhi',
    appPassword: 'secret',
  );

  const board = DeckBoard(
    id: 7,
    title: '拖动看板',
    stacks: [
      DeckStack(id: 11, title: '待办', boardId: 7, order: 1, cards: [
        DeckCard(
            id: 101,
            stackId: 11,
            title: 'A',
            description: '',
            type: 'plain',
            order: 1,
            lastModified: 1,
            archived: false),
        DeckCard(
            id: 102,
            stackId: 11,
            title: 'B',
            description: '',
            type: 'plain',
            order: 2,
            lastModified: 1,
            archived: false),
        DeckCard(
            id: 103,
            stackId: 11,
            title: 'C',
            description: '',
            type: 'plain',
            order: 3,
            lastModified: 1,
            archived: false),
      ]),
      DeckStack(id: 12, title: '完成', boardId: 7, order: 2),
    ],
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-move');
    store = LocalStore(accountId: account.id, root: dir);
    await store.writeBoard(board);
    await store.writeBoards([board]);
    container = ProviderContainer(overrides: [
      settingsProvider.overrideWith(
        (ref) async => const DeckSettings(
          accounts: [account],
          activeAccountId: 'https://offline.example|ianzhi',
        ),
      ),
      localStoreProvider.overrideWithValue(store),
    ]);
  });

  tearDown(() async {
    container.dispose();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('拖到另一列：落到指定位置并排序', () async {
    final actions = container.read(deckActionsProvider);
    final card = board.stacks.first.cards.first; // A
    await actions.moveCard(board, card, board.stacks[1], index: 0);

    final cached = await store.readBoard(7);
    final done = cached!.board.stacks[1].cards;
    expect(done.map((c) => c.title), ['A']);
    expect(done.single.stackId, 12);
    // Deck 的 order 是 0 起的。
    expect(done.single.order, 0);
    expect(cached.board.stacks[0].cards.map((c) => c.title), ['B', 'C']);
  });

  test('同列内拖动后整列序号连续', () async {
    final actions = container.read(deckActionsProvider);
    final card = board.stacks.first.cards.first; // A 拖到 C 之后
    await actions.moveCard(board, card, board.stacks.first, index: 2);

    final cached = await store.readBoard(7);
    final cards = cached!.board.stacks.first.cards;
    expect(cards.map((c) => c.title), ['B', 'C', 'A']);
    expect(cards.map((c) => c.order), [0, 1, 2]);
  });

  test('同列内拖动：插到目标位置而不是末尾', () async {
    final actions = container.read(deckActionsProvider);
    final card = board.stacks.first.cards.first; // A 拖到 C 之后
    await actions.moveCard(board, card, board.stacks.first, index: 2);

    final cached = await store.readBoard(7);
    expect(cached!.board.stacks.first.cards.map((c) => c.title), ['B', 'C', 'A']);
  });

  test('拖拽走的是 Deck 的 reorder 接口，带新的 order 与目标列', () async {
    final actions = container.read(deckActionsProvider);
    final card = board.stacks.first.cards[1]; // B
    await actions.moveCard(board, card, board.stacks[1], index: 0);

    final queue = await store.readQueue();
    final op = queue.single;
    expect(op.method, 'PUT');
    // 目标列必须在路径里：Deck 的路由参数会覆盖 body 里的 stackId。
    expect(op.path, '/boards/7/stacks/12/cards/102/reorder');
    expect(op.body!['stackId'], 12);
    expect(op.body!['order'], 0);
  });
}
