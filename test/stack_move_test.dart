// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 列的拖动排序：本地立刻生效，联网时推 /stacks/{id}/reorder。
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
    title: '列顺序',
    stacks: [
      DeckStack(id: 11, title: '待办', boardId: 7, order: 0),
      DeckStack(id: 12, title: '进行中', boardId: 7, order: 1),
      DeckStack(id: 13, title: '完成', boardId: 7, order: 2),
    ],
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-stack-move');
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

  test('把「完成」拖到最前面', () async {
    final actions = container.read(deckActionsProvider);
    final done = board.stacks[2];
    await actions.moveStack(board, done, 0);

    final cached = await store.readBoard(7);
    expect(cached!.board.activeStacks.map((s) => s.title), ['完成', '待办', '进行中']);
    expect(cached.board.activeStacks.map((s) => s.order), [0, 1, 2]);

    final op = (await store.readQueue()).single;
    expect(op.method, 'PUT');
    expect(op.path, '/stacks/13/reorder');
    expect(op.body!['order'], 0);
    // 列的排序在 Deck 那组不带 api/v1.0 的老路由里。
    expect(op.legacy, isTrue);
  });

  test('挪到原位不发请求', () async {
    final actions = container.read(deckActionsProvider);
    await actions.moveStack(board, board.stacks[1], 1);
    expect(await store.readQueue(), isEmpty);
  });
}
