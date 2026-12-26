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

/// 列改名 / 拖排序最后落到哪个请求上。
///
/// 这两条以前是 provider 里自己拼 URL，客户端里另有一份；这里用真实 HTTP
/// 服务器盯住线格式，两边一旦走岔就会红。
void main() {
  late HttpServer server;
  late Directory dir;
  late LocalStore store;
  late ProviderContainer container;
  late List<({String method, String path, Map<String, dynamic>? body})> calls;

  const board = DeckBoard(
    id: 7,
    title: 'Sprint',
    stacks: [
      DeckStack(id: 11, title: '待办', boardId: 7, order: 0),
      DeckStack(id: 12, title: '进行中', boardId: 7, order: 1),
      DeckStack(id: 13, title: '完成', boardId: 7, order: 2),
    ],
  );

  setUp(() async {
    HttpOverrides.global = null;
    calls = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final raw = await utf8.decoder.bind(req).join();
      final body =
          raw.isEmpty ? null : jsonDecode(raw) as Map<String, dynamic>;
      calls.add((method: req.method, path: req.uri.path, body: body));
      req.response.headers.contentType = ContentType.json;
      if (req.uri.path.endsWith('/stacks')) {
        req.response.write(jsonEncode([
          {'id': 11, 'title': '待办', 'order': 0},
          {'id': 12, 'title': '进行中', 'order': 1},
          {'id': 13, 'title': '完成', 'order': 2},
        ]));
      } else {
        req.response.write('{"id":7,"title":"Sprint","labels":[]}');
      }
      await req.response.close();
    });

    final account = DeckAccount(
      id: 'http://127.0.0.1:${server.port}|ianzhi',
      baseUrl: 'http://127.0.0.1:${server.port}',
      username: 'ianzhi',
      appPassword: 'secret',
    );
    SharedPreferences.setMockInitialValues({
      'nc_deck_settings_v3': jsonEncode(
        DeckSettings(accounts: [account], activeAccountId: account.id)
            .toJson(),
      ),
    });
    dir = await Directory.systemTemp.createTemp('deck-stack-order');
    store = LocalStore(accountId: account.id, root: dir);
    await store.writeBoards(const [board]);
    await store.writeBoard(board);

    container = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
    ]);
    await container.read(settingsProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await server.close(force: true);
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('列排序走老路由 PUT /index.php/apps/deck/stacks/{id}/reorder，order 从 0 起',
      () async {
    final actions = container.read(deckActionsProvider);

    // 「完成」拖到最前面。
    await actions.moveStack(board, board.stacks[2], 0);

    final call = calls.firstWhere((c) => c.path.contains('/reorder'));
    expect(call.method, 'PUT');
    expect(call.path, '/index.php/apps/deck/stacks/13/reorder');
    expect(call.body, {'order': 0});
  });

  test('列改名走 v1.0 的 PUT /boards/7/stacks/{id}，带全量字段', () async {
    final actions = container.read(deckActionsProvider);

    await actions.renameStack(board, board.stacks[0], '稍后做');

    final call = calls.firstWhere(
        (c) => c.method == 'PUT' && c.path.contains('/stacks/11'));
    expect(call.path, '/index.php/apps/deck/api/v1.0/boards/7/stacks/11');
    expect(call.body,
        {'title': '稍后做', 'order': 0, 'archived': false});
  });
}
