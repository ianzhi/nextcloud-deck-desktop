// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 验证「本地优先」：断网时写操作立刻在本地生效，并排进同步队列。
///
/// 这里用一个连不上的端口当服务器（连接被拒 = 离线），
/// 所以走的是真实代码路径，而不是 mock 出来的异常。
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
    title: '离线看板',
    stacks: [
      DeckStack(id: 11, title: '待办', boardId: 7, order: 1),
      DeckStack(id: 12, title: '完成', boardId: 7, order: 2),
    ],
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-local-first');
    store = LocalStore(accountId: account.id, root: dir);
    await store.writeBoard(board);
    await store.writeBoards([board]);
    container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(
          (ref) async => const DeckSettings(
            accounts: [account],
            activeAccountId: 'https://offline.example|ianzhi',
          ),
        ),
        localStoreProvider.overrideWithValue(store),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('断网新建卡片：本地立刻有，并排队等同步', () async {
    final actions = container.read(deckActionsProvider);
    final stack = board.stacks.first;

    final ok = await actions.createCard(stack, '断网写的卡片');
    expect(ok, isTrue);

    final cached = await store.readBoard(7);
    final cards = cached!.board.stacks.first.cards;
    expect(cards.map((c) => c.title), contains('断网写的卡片'));
    // 离线新建用临时负数 id，同步后会被服务端 id 取代。
    expect(cards.last.id, lessThan(0));

    final queue = await store.readQueue();
    expect(queue.length, 1);
    expect(queue.single.method, 'POST');
    expect(queue.single.path, '/boards/7/stacks/11/cards');
    expect(queue.single.body!['title'], '断网写的卡片');

    final sync = container.read(syncControllerProvider);
    expect(sync.offline, isTrue);
    expect(sync.pending, 1);
  });

  test('断网改一张还没同步的卡片：改的是队列里的那条 POST，不新增请求', () async {
    final actions = container.read(deckActionsProvider);
    final stack = board.stacks.first;

    await actions.createCard(stack, '第一版标题');
    var cached = (await store.readBoard(7))!.board;
    final tempCard = cached.stacks.first.cards.single;
    expect(tempCard.id, lessThan(0));

    await actions.updateCard(cached, tempCard, title: '第二版标题');

    cached = (await store.readBoard(7))!.board;
    expect(cached.stacks.first.cards.single.title, '第二版标题');

    final queue = await store.readQueue();
    expect(queue.length, 1, reason: '不应该多出一条指向临时 id 的 PUT');
    expect(queue.single.method, 'POST');
    expect(queue.single.body!['title'], '第二版标题');
  });

  test('断网删掉还没同步的卡片：本地消失，队列清空，服务器上从没存在过', () async {
    final actions = container.read(deckActionsProvider);
    final stack = board.stacks.first;

    await actions.createCard(stack, '待删卡片');
    final cached = (await store.readBoard(7))!.board;
    final tempCard = cached.stacks.first.cards.single;

    await actions.deleteCard(cached, tempCard);

    final after = (await store.readBoard(7))!.board;
    expect(after.stacks.first.cards, isEmpty);
    expect(await store.readQueue(), isEmpty);
  });

  test('断网把卡片移到另一列：本地换列，队列里是 reorder 请求', () async {
    final actions = container.read(deckActionsProvider);
    const boardWithCard = DeckBoard(
      id: 7,
      title: '离线看板',
      stacks: [
        DeckStack(id: 11, title: '待办', boardId: 7, order: 1, cards: [
          DeckCard(
            id: 99,
            stackId: 11,
            title: '已有卡片',
            description: '',
            type: 'plain',
            order: 1,
            lastModified: 1700000000,
            archived: false,
          ),
        ]),
        DeckStack(id: 12, title: '完成', boardId: 7, order: 2),
      ],
    );
    await store.writeBoard(boardWithCard);

    final card = boardWithCard.stacks.first.cards.single;
    final toStack = boardWithCard.stacks[1];
    await actions.moveCard(boardWithCard, card, toStack);

    final cached = (await store.readBoard(7))!.board;
    expect(cached.stacks[1].cards.single.id, 99);
    expect(cached.stacks[0].cards, isEmpty);

    final queue = await store.readQueue();
    expect(queue.single.method, 'PUT');
    // 目标列在路径里，order 0 起。
    expect(queue.single.path, '/boards/7/stacks/12/cards/99/reorder');
    expect(queue.single.body, {'order': 0, 'stackId': 12});
  });

  test('连续新建使用按库持久化的单调负数 id，不依赖时间戳', () async {
    final actions = container.read(deckActionsProvider);
    final stack = board.stacks.first;

    await actions.createCard(stack, '第一张');
    await actions.createCard(stack, '第二张');

    final cached = (await store.readBoard(7))!.board;
    final ids = cached.stacks.first.cards.map((c) => c.id).toList();
    // 同一微秒连建也不能撞 id：序列从 -1 起逐条递减。
    expect(ids, [-1, -2]);

    final queue = await store.readQueue();
    expect(queue.map((op) => op.localId), [-1, -2]);
  });
}
