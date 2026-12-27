import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 只统计调用次数的假客户端：手动同步该拉什么就拉什么。
class _FakeClient extends DeckClient {
  _FakeClient()
      : super(
          baseUrl: 'https://a.example.com',
          username: 'bob',
          appPassword: 'secret',
        );

  int boardsCalls = 0;
  int boardCalls = 0;

  void reset() {
    boardsCalls = 0;
    boardCalls = 0;
  }

  @override
  Future<List<DeckBoard>> fetchBoards({bool details = false}) async {
    boardsCalls++;
    return const [DeckBoard(id: 7, title: '亚马逊运营')];
  }

  @override
  Future<DeckBoard> fetchBoard(int boardId, {DeckBoard? cached}) async {
    boardCalls++;
    return const DeckBoard(id: 7, title: '亚马逊运营');
  }
}

/// 让缓存流的 provider 处于「有人听」的状态，和真实界面一致；
/// 这样 syncNow 里的 invalidate 只是正常重建，而不是在无人监听的容器里首建。
ProviderContainer _container(_FakeClient client, {int? boardId}) {
  final container = ProviderContainer(overrides: [
    deckClientProvider.overrideWithValue(client),
    localStoreProvider.overrideWithValue(null),
    currentBoardIdProvider.overrideWithValue(boardId),
  ]);
  container.listen(boardsProvider, (_, __) {});
  container.listen(boardProvider, (_, __) {});
  return container;
}

void main() {
  test('syncNow 会拉看板清单和当前看板，并记下同步时间', () async {
    final client = _FakeClient();
    final container = _container(client, boardId: 7);
    addTearDown(container.dispose);

    // 先让首屏那一轮读缓存的请求跑完，再把计数清零，只看手动同步这一次。
    await Future<void>.delayed(const Duration(milliseconds: 20));
    client.reset();

    await container.read(syncControllerProvider.notifier).syncNow();

    expect(client.boardsCalls, 1);
    expect(client.boardCalls, 1);
    final state = container.read(syncControllerProvider);
    expect(state.syncing, isFalse);
    expect(state.offline, isFalse);
    expect(state.lastSyncedAt, isNotNull);
  });

  test('同步进行中重复点击不会打第二次请求', () async {
    final client = _FakeClient();
    final container = _container(client, boardId: 7);
    addTearDown(container.dispose);

    await Future<void>.delayed(const Duration(milliseconds: 20));
    client.reset();

    final sync = container.read(syncControllerProvider.notifier);
    await Future.wait([sync.syncNow(), sync.syncNow()]);

    expect(client.boardsCalls, 1);
    expect(client.boardCalls, 1);
  });

  test('没有当前看板时只拉清单', () async {
    final client = _FakeClient();
    final container = _container(client);
    addTearDown(container.dispose);

    await Future<void>.delayed(const Duration(milliseconds: 20));
    client.reset();

    await container.read(syncControllerProvider.notifier).syncNow();

    expect(client.boardsCalls, 1);
    expect(client.boardCalls, 0);
  });
}
