// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 服务器/网关 5xx 时不能把有缓存的用户挡在错误页外面：
/// 页面照常显示本地那份，只在同步条上写「服务器不可用」。
class _DownClient extends DeckClient {
  _DownClient({this.status = 502})
      : super(
          baseUrl: 'https://a.example.com',
          username: 'bob',
          appPassword: 'secret',
        );

  final int status;

  DeckException get _error =>
      DeckException(DeckStrings.current.errorServerUnavailable(status),
          statusCode: status);

  @override
  Future<List<DeckBoard>> fetchBoards({bool details = false}) async => throw _error;

  @override
  Future<DeckBoard> fetchBoard(int boardId, {DeckBoard? cached}) async => throw _error;
}

void main() {
  late Directory dir;
  late LocalStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-server-down');
    store = LocalStore(accountId: 'bob', root: dir);
  });

  tearDown(() async {
    await store.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<ProviderContainer> containerWith(_DownClient client) async {
    await store.writeBoards([
      const DeckBoard(id: 7, title: '亚马逊运营'),
      const DeckBoard(id: 8, title: '卡册开发'),
    ]);
    await store.writeBoard(const DeckBoard(
      id: 7,
      title: '亚马逊运营',
      stacks: [
        DeckStack(id: 11, title: '待办', boardId: 7, order: 0, cards: [
          DeckCard(
            id: 21,
            stackId: 11,
            title: '补货',
            description: '',
            type: 'plain',
            order: 0,
            lastModified: 1,
            archived: false,
          ),
        ]),
      ],
    ));
    final c = ProviderContainer(overrides: [
      deckClientProvider.overrideWithValue(client),
      localStoreProvider.overrideWithValue(store),
      currentBoardIdProvider.overrideWithValue(7),
    ]);
    addTearDown(c.dispose);
    c.listen(boardsProvider, (_, __) {});
    c.listen(boardProvider, (_, __) {});
    return c;
  }

  test('502 时看板清单退回缓存，不抛错误', () async {
    final c = await containerWith(_DownClient());

    await Future<void>.delayed(const Duration(milliseconds: 80));

    final async = c.read(boardsProvider);
    expect(async.hasError, isFalse, reason: '有缓存就不该把错误丢到界面');
    expect(async.value?.map((b) => b.id), [7, 8]);

    final sync = c.read(syncControllerProvider);
    expect(sync.offline, isFalse, reason: '网是通的，不能报「离线」误导用户');
    expect(sync.serverStatus, 502);
    expect(sync.banner(DeckStrings.current),
        DeckStrings.current.serverUnavailableShowingCache(502));
  });

  test('502 时当前看板照样从缓存出，列和卡片都在', () async {
    final c = await containerWith(_DownClient());

    await Future<void>.delayed(const Duration(milliseconds: 80));

    final async = c.read(boardProvider);
    expect(async.hasError, isFalse);
    expect(async.value?.title, '亚马逊运营');
    expect(async.value?.stacks.single.cards.single.title, '补货');
  });

  test('503 也一样；恢复在线后状态自动清掉', () async {
    final c = await containerWith(_DownClient(status: 503));
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(c.read(syncControllerProvider).serverStatus, 503);

    c.read(syncControllerProvider.notifier).markOnline();
    final sync = c.read(syncControllerProvider);
    expect(sync.serverStatus, isNull);
    expect(sync.needsAttention, isFalse);
  });

  test('没有缓存又碰上 502：仍然报错，但错误文案可读', () async {
    final empty = LocalStore(accountId: 'alice', root: dir);
    addTearDown(empty.close);
    final c = ProviderContainer(overrides: [
      deckClientProvider.overrideWithValue(_DownClient()),
      localStoreProvider.overrideWithValue(empty),
    ]);
    addTearDown(c.dispose);
    c.listen(boardsProvider, (_, __) {});

    await Future<void>.delayed(const Duration(milliseconds: 80));

    final async = c.read(boardsProvider);
    expect(async.hasError, isTrue);
    expect('${async.error}', contains('502'));
  });
}
