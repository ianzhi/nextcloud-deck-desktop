// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 删看板之后，本地缓存和界面状态都不能还留着它。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late LocalStore store;
  late HttpServer server;
  late ProviderContainer container;

  const board = DeckBoard(id: 7, title: '要删的看板');
  const other = DeckBoard(id: 8, title: '留下的看板');

  setUp(() async {
    // Flutter 的测试绑定默认把 HTTP 全部拦成 400，这里要打真端口。
    HttpOverrides.global = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      if (req.method == 'DELETE') {
        req.response.statusCode = 200;
      } else if (req.uri.path.contains('/stacks')) {
        // 看板详情（列 + 卡片）已经不存在了。
        req.response.write('[]');
      } else {
        // 删完后前端还会再拉一次清单，服务器上已经没有了。
        req.response.write('[{"id":8,"title":"留下的看板"}]');
      }
      await req.response.close();
    });

    final account = DeckAccount(
      id: 'http://127.0.0.1:${server.port}|ianzhi',
      baseUrl: 'http://127.0.0.1:${server.port}',
      username: 'ianzhi',
      appPassword: 'secret',
      lastBoardId: 7,
    );
    // 账号直接写进配置存储，动作层里的「记住/清除上次看板」才有东西可改。
    SharedPreferences.setMockInitialValues({
      'nc_deck_settings_v3': jsonEncode(
        DeckSettings(accounts: [account], activeAccountId: account.id)
            .toJson(),
      ),
    });
    dir = await Directory.systemTemp.createTemp('deck-delete-board');
    store = LocalStore(accountId: account.id, root: dir);
    await store.writeBoards(const [board, other]);
    await store.writeBoard(board);
    await store.writeBoard(other);

    container = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
    ]);
    // deckClientProvider 依赖异步的设置，先等它落定再取动作层。
    await container.read(settingsProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await server.close(force: true);
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('删掉看板：缓存清单、详情、选中状态、账号记忆全部清掉', () async {
    container.read(selectedBoardIdProvider.notifier).state = board.id;

    final actions = container.read(deckActionsProvider);
    expect(await actions.deleteBoard(board), isTrue);

    expect((await store.readBoards())!.boards.map((b) => b.title), ['留下的看板']);
    expect(await store.readBoard(board.id), isNull);
    expect(container.read(selectedBoardIdProvider), isNull);
    expect(container.read(activeAccountProvider)!.lastBoardId, isNull);
  });

  test('服务器删除失败时不动本地缓存', () async {
    await server.close(force: true);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);

    final actions = container.read(deckActionsProvider);
    expect(await actions.deleteBoard(board), isFalse);

    expect((await store.readBoards())!.boards, hasLength(2));
    expect(await store.readBoard(board.id), isNotNull);
  });
}
