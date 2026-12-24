// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 标签 CRUD：路径、请求体、以及删标签后本地缓存里的卡片引用要一起清掉。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late LocalStore store;
  late HttpServer server;
  late ProviderContainer container;

  /// 服务端收到的请求，测试逐条断言路径与请求体。
  late List<({String method, String path, Map<String, dynamic>? body})>
      calls;

  const board = DeckBoard(id: 7, title: 'Sprint');
  const label = DeckLabel(id: 3, title: 'Bug', color: 'FF7A66');
  final boardWithLabel = DeckBoard(
    id: 7,
    title: 'Sprint',
    labels: const [label, DeckLabel(id: 4, title: 'Docs', color: '31CC7C')],
    stacks: const [
      DeckStack(
        id: 11,
        title: '待办',
        boardId: 7,
        order: 1,
        cards: [
          DeckCard(
            id: 21,
            stackId: 11,
            title: '修登录',
            description: '',
            type: 'plain',
            order: 1,
            lastModified: 100,
            archived: false,
            labels: [label],
          ),
        ],
      ),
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
      if (req.method == 'POST' && req.uri.path.endsWith('/labels')) {
        req.response.write('{"id":9,"title":"${body!['title']}",'
            '"color":"${body['color']}"}');
      } else if (req.method == 'PUT' && req.uri.path.contains('/labels/')) {
        req.response.write('{"id":3,"title":"${body!['title']}",'
            '"color":"${body['color']}"}');
      } else if (req.method == 'DELETE') {
        req.response.write('');
      } else {
        // 重拉板详情：只给元数据，列走 /stacks。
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
    dir = await Directory.systemTemp.createTemp('deck-labels');
    store = LocalStore(accountId: account.id, root: dir);
    await store.writeBoards(const [board]);
    await store.writeBoard(boardWithLabel);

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

  test('新建标签：POST /boards/7/labels，颜色去掉 # 并转大写', () async {
    final client = container.read(deckClientProvider)!;
    final created = await client.createLabel(
      boardId: 7,
      title: '  Bug  ',
      color: '#ff7a66',
    );

    final call = calls.last;
    expect(call.method, 'POST');
    expect(call.path, '/index.php/apps/deck/api/v1.0/boards/7/labels');
    expect(call.body, {'title': 'Bug', 'color': 'FF7A66'});
    expect(created.id, 9);
  });

  test('改标签：PUT /boards/7/labels/3，三位缩写颜色展开成六位', () async {
    final client = container.read(deckClientProvider)!;
    await client.updateLabel(
      boardId: 7,
      labelId: 3,
      title: 'Bugfix',
      color: 'f7a',
    );

    final call = calls.last;
    expect(call.method, 'PUT');
    expect(call.path, '/index.php/apps/deck/api/v1.0/boards/7/labels/3');
    expect(call.body, {'title': 'Bugfix', 'color': 'FF77AA'});
  });

  test('删标签：DELETE 后本地缓存里板和卡片都不再引用它', () async {
    final actions = container.read(deckActionsProvider);
    expect(await actions.deleteBoardLabel(boardWithLabel, label), isTrue);

    final call = calls.last;
    expect(call.method, 'DELETE');
    expect(call.path, '/index.php/apps/deck/api/v1.0/boards/7/labels/3');

    final cached = (await store.readBoard(7))!.board;
    expect(cached.labels.map((l) => l.id), [4]);
    expect(cached.stacks.single.cards.single.labels, isEmpty);
  });

  test('服务端拒绝时不动本地缓存', () async {
    await server.close(force: true);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      req.response.statusCode = 400;
      req.response.write('{"message":"label name too long"}');
      await req.response.close();
    });

    final actions = container.read(deckActionsProvider);
    expect(await actions.deleteBoardLabel(boardWithLabel, label), isFalse);

    final cached = (await store.readBoard(7))!.board;
    expect(cached.labels, hasLength(2));
  });
}
