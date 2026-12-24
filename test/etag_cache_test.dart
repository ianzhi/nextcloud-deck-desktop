// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_test/flutter_test.dart';

/// ETag 条件请求：带上 `If-None-Match`，命中 304 就抛 [DeckNotModified]，
/// 让上层继续用本地缓存；200 才更新台账。
void main() {
  late Directory dir;
  late HttpServer server;
  late DeckClient client;
  late Map<String, String> etags;
  late int version;
  late List<String> seen;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-etag');
    final store = LocalStore(accountId: 'etag', root: dir);
    // 台账落盘：读走本地库，写也写回本地库（真正跑的是生产代码那条路）。
    client = DeckClient(
      baseUrl: 'http://127.0.0.1:0',
      username: 'ianzhi',
      appPassword: 'secret',
    );
    client.etags.attach(
      load: store.readEtag,
      save: (key, etag) => store.writeEtag(key, etag),
    );

    etags = {'/boards': 'v1', '/boards/7': 'b1', '/boards/7/stacks': 's1'};
    version = 1;
    seen = [];

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    // 端口是随机的，client 里的 baseUrl 得换成真实端口。
    final real = DeckClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      username: 'ianzhi',
      appPassword: 'secret',
      etags: client.etags,
    );
    client = real;

    server.listen((req) async {
      await utf8.decoder.bind(req).join();
      final path = req.uri.path
          .replaceFirst('/index.php/apps/deck/api/v1.0', '');
      final ifNoneMatch = req.headers.value('If-None-Match');
      seen.add('$path ${ifNoneMatch ?? '-'}');
      final tag = etags[path];
      if (tag != null && ifNoneMatch == tag) {
        req.response.statusCode = 304;
        req.response.headers.set('ETag', tag);
        await req.response.close();
        return;
      }
      req.response.headers.contentType = ContentType.json;
      if (tag != null) req.response.headers.set('ETag', tag);
      if (path == '/boards') {
        req.response.write(jsonEncode([
          {'id': 7, 'title': '亚马逊运营 v$version', 'color': '0082C9'},
        ]));
      } else if (path == '/boards/7') {
        req.response
            .write(jsonEncode({'id': 7, 'title': '亚马逊运营', 'color': '0082C9'}));
      } else if (path == '/boards/7/stacks') {
        req.response.write(jsonEncode([
          {'id': 3, 'title': '待办 v$version', 'order': 0, 'cards': []},
        ]));
      } else {
        req.response.statusCode = 404;
      }
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('板清单：第一次 200 记下 etag，第二次 304', () async {
    final first = await client.fetchBoards();
    expect(first.single.title, '亚马逊运营 v1');
    expect(seen[0], '/boards -');

    await expectLater(client.fetchBoards(), throwsA(isA<DeckNotModified>()));
    expect(seen[1], '/boards v1');
  });

  test('单板：两个接口都 304 才算没变', () async {
    await client.fetchBoard(7);
    expect(seen, [
      '/boards/7 -',
      '/boards/7/stacks -',
    ]);

    await expectLater(client.fetchBoard(7), throwsA(isA<DeckNotModified>()));
    expect(seen.sublist(2), ['/boards/7 b1', '/boards/7/stacks s1']);
  });

  test('只变列的时候补拉元数据，仍然拿到新数据', () async {
    await client.fetchBoard(7);
    // 只让 stacks 的 etag 失效，元数据还是 304。
    etags['/boards/7/stacks'] = 's2';
    version = 2;

    final board = await client.fetchBoard(7);
    expect(board.stacks.single.title, '待办 v2');
    // 元数据那次 304 后补拉了一次（不带 If-None-Match）。
    expect(seen.sublist(2), [
      '/boards/7 b1',
      '/boards/7/stacks s1',
      '/boards/7 -',
    ]);
  });

  test('etag 落到本地库，换个客户端实例也认', () async {
    await client.fetchBoards();
    final fresh = DeckClient(
      baseUrl: 'http://127.0.0.1:${server.port}',
      username: 'ianzhi',
      appPassword: 'secret',
    );
    // 新实例不带内存台账，靠 attach 从库里读回来。
    final store = LocalStore(accountId: 'etag', root: dir);
    fresh.etags.attach(
      load: store.readEtag,
      save: (key, etag) => store.writeEtag(key, etag),
    );
    await expectLater(fresh.fetchBoards(), throwsA(isA<DeckNotModified>()));
    expect(seen.last, '/boards v1');
  });
}
