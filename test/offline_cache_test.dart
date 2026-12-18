// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/secret_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('模型 → 缓存文件 → 模型', () {
    test('看板/列/卡片/标签都能无损往返', () {
      final board = DeckBoard(
        id: 7,
        title: '亚马逊运营',
        color: 'FF7A00',
        labels: const [DeckLabel(id: 3, title: '合规', color: 'FF5F57')],
        stacks: [
          DeckStack(
            id: 11,
            title: '待办',
            boardId: 7,
            order: 1,
            cards: [
              DeckCard(
                id: 21,
                stackId: 11,
                title: '补货',
                description: 'FBA 头程',
                type: 'plain',
                order: 2,
                lastModified: 1700000000,
                archived: false,
                dueDate: DateTime(2026, 3, 1, 9, 30),
                labels: const [
                  DeckLabel(id: 3, title: '合规', color: 'FF5F57'),
                ],
                assignedUsers: const ['ianzhi'],
                commentCount: 2,
                attachmentCount: 1,
              ),
            ],
          ),
        ],
      );

      final restored = DeckBoard.fromJson(
        jsonDecode(jsonEncode(board.toJson())) as Map<String, dynamic>,
      );

      expect(restored.id, 7);
      expect(restored.labels.single.title, '合规');
      final stack = restored.stacks.single;
      expect(stack.title, '待办');
      expect(stack.boardId, 7);
      final card = stack.cards.single;
      expect(card.title, '补货');
      expect(card.description, 'FBA 头程');
      expect(card.lastModified, 1700000000);
      expect(card.dueDate, DateTime(2026, 3, 1, 9, 30));
      expect(card.assignedUsers, ['ianzhi']);
      expect(card.commentCount, 2);
      expect(card.labels.single.id, 3);
    });
  });

  group('本地缓存', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('deck-cache-test');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('看板详情可以落盘再读回，并带上 fetchedAt', () async {
      final store = LocalStore(accountId: 'https://a.example|bob', root: dir);
      const board = DeckBoard(id: 1, title: '看板');

      await store.writeBoard(board);
      final cached = await store.readBoard(1);

      expect(cached, isNotNull);
      expect(cached!.board.title, '看板');
      expect(
        DateTime.now().difference(cached.fetchedAt).inMinutes.abs() < 1,
        isTrue,
      );
      // 别的看板没有缓存。
      expect(await store.readBoard(2), isNull);
    });

    test('看板清单缓存 + 坏文件不炸', () async {
      final store = LocalStore(accountId: 'acc', root: dir);
      await store.writeBoards(const [
        DeckBoard(id: 1, title: 'A'),
        DeckBoard(id: 2, title: 'B'),
      ]);
      final cached = await store.readBoards();
      expect(cached!.boards.map((b) => b.title), ['A', 'B']);

      await File('${dir.path}/board-1.json').writeAsString('{坏掉的');
      expect(await store.readBoard(1), isNull);
    });

    test('离线队列按序入队、落盘、可读回', () async {
      final store = LocalStore(accountId: 'acc', root: dir);
      expect(await store.readQueue(), isEmpty);

      final n1 = await store.enqueue(PendingOp(
        method: 'POST',
        path: '/boards/1/stacks/2/cards',
        body: const {'title': '第一条', 'type': 'plain', 'order': 1},
        createdAt: DateTime(2026, 1, 1),
      ));
      final n2 = await store.enqueue(PendingOp(
        method: 'PUT',
        path: '/boards/1/stacks/2/cards/9',
        body: const {'title': '改名'},
        createdAt: DateTime(2026, 1, 2),
      ));
      expect([n1, n2], [1, 2]);

      final ops = await store.readQueue();
      expect(ops.length, 2);
      expect(ops.first.method, 'POST');
      expect(ops.first.body!['title'], '第一条');
      expect(ops.first.describe, '新建卡片');
      expect(ops.last.describe, '更新卡片');

      await store.clearQueue();
      expect(await store.readQueue(), isEmpty);
    });
  });

  group('断网判定与重放', () {
    test('连不上服务器时抛 DeckOfflineException，并带上原始请求', () async {
      // 9 号端口通常没人监听，连接会被直接拒绝。
      final client = DeckClient(
        baseUrl: 'http://127.0.0.1:9',
        username: 'u',
        appPassword: 'p',
        timeout: const Duration(seconds: 2),
      );

      Object? caught;
      try {
        await client.createCard(boardId: 1, stackId: 2, title: '断网卡片');
      } catch (e) {
        caught = e;
      }

      expect(caught, isA<DeckOfflineException>());
      final op = (caught as DeckOfflineException).op;
      expect(op.method, 'POST');
      expect(op.path, '/boards/1/stacks/2/cards');
      expect(op.body!['title'], '断网卡片');
    });

    test('replay 把排队的请求原样发出去', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final seen = <Map<String, dynamic>>[];
      server.listen((req) async {
        final body = await utf8.decoder.bind(req).join();
        seen.add({'method': req.method, 'path': req.uri.path, 'body': body});
        req.response
          ..statusCode = 201
          ..write('{"id":1}')
          ..close();
      });
      addTearDown(() => server.close(force: true));

      final client = DeckClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        username: 'u',
        appPassword: 'p',
      );
      await client.replay(PendingOp(
        method: 'POST',
        path: '/boards/1/stacks/2/cards',
        body: const {'title': '补发', 'type': 'plain', 'order': 3},
        createdAt: DateTime.now(),
      ));

      expect(seen.single['method'], 'POST');
      expect(seen.single['path'], '/index.php/apps/deck/api/v1.0/boards/1/stacks/2/cards');
      final body = jsonDecode(seen.single['body'] as String) as Map;
      expect(body['title'], '补发');
      expect(body['order'], 3);
    });
  });

  group('应用密码进钥匙串', () {
    test('密码不落 plist，钥匙串里能读回来', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final secrets = MemorySecretStore();
      final store = ConfigStore(secrets: secrets, prefs: Future.value(prefs));

      const account = DeckAccount(
        id: 'https://cloud.example.com|ianzhi',
        baseUrl: 'https://cloud.example.com',
        username: 'ianzhi',
        appPassword: 'super-secret-token',
        displayName: 'Ian',
        lastBoardId: 5,
      );
      await store.save(const DeckSettings(
        accounts: [account],
        activeAccountId: 'https://cloud.example.com|ianzhi',
      ));

      final raw = prefs.getString('nc_deck_settings_v3')!;
      expect(raw.contains('super-secret-token'), isFalse,
          reason: 'plist 里不能再出现密码明文');
      expect(raw.contains('cloud.example.com'), isTrue);

      final loaded = await store.load();
      expect(loaded.accounts.single.appPassword, 'super-secret-token');
      expect(loaded.accounts.single.lastBoardId, 5);
      expect(store.secretsSecure, isTrue);
    });

    test('老版本留在 plist 里的明文会被搬到钥匙串并抹掉', () async {
      const legacy = '{"accounts":[{"id":"https://old.example.com|a",'
          '"baseUrl":"https://old.example.com","username":"a",'
          '"appPassword":"legacy-pass","lastBoardId":2}],'
          '"activeAccountId":"https://old.example.com|a"}';
      SharedPreferences.setMockInitialValues({
        'nc_deck_settings_v3': legacy,
      });
      final prefs = await SharedPreferences.getInstance();
      final secrets = MemorySecretStore();
      final store = ConfigStore(secrets: secrets, prefs: Future.value(prefs));

      final loaded = await store.load();
      expect(loaded.accounts.single.appPassword, 'legacy-pass');
      expect(
        await secrets.read(
            ConfigStore.secretKeyFor('https://old.example.com|a')),
        'legacy-pass',
      );

      final rewritten = prefs.getString('nc_deck_settings_v3')!;
      expect(rewritten.contains('legacy-pass'), isFalse);
    });
  });
}
