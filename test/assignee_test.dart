// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body, {this.status = 200});

  final Object body;
  final int status;
  final List<RequestOptions> seen = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

DeckClient _client(HttpClientAdapter adapter) => DeckClient(
      baseUrl: 'https://pan.example.com',
      username: 'ianzhi',
      appPassword: 'secret',
      dio: Dio()..httpClientAdapter = adapter,
    );

void main() {
  test('看板成员解析：participant 里嵌 uid / displayname', () async {
    final adapter = _FakeAdapter([
      {
        'participant': {
          'primaryKey': 'ianzhi',
          'uid': 'ianzhi',
          'displayname': 'Ian'
        },
        'type': 0,
        'owner': true,
        'boardId': 2,
      },
      {
        'participant': {'primaryKey': 'amy', 'uid': 'amy', 'displayname': ''},
        'type': 0,
        'owner': false,
        'boardId': 2,
      },
    ]);

    final participants = await _client(adapter).fetchParticipants(2);
    // Deck 1.19 起 `/participants` 返回 405，成员走 `/users`。
    expect(adapter.seen.single.uri.path,
        '/index.php/apps/deck/api/v1.0/boards/2/users');
    expect(participants.map((p) => p.uid), ['ianzhi', 'amy']);
    expect(participants.first.displayName, 'Ian');
    expect(participants.first.owner, isTrue);
    // 没有 displayname 时回落到 uid，不要显示成空白。
    expect(participants.last.displayName, 'amy');
  });

  test('服务器没有成员接口（405）时返回空列表，且不再重复请求', () async {
    final adapter = _FakeAdapter({'message': 'no such route'}, status: 405);
    final client = _client(adapter);

    expect(await client.fetchParticipants(2), isEmpty);
    // 撞过一次 405 就记住，别每次进看板都再试一遍。
    expect(await client.fetchParticipants(2), isEmpty);
    expect(adapter.seen, hasLength(1));
  });

  test('指派与取消指派走独立的两个动作', () async {
    final adapter = _FakeAdapter({'status': 200});
    final client = _client(adapter);

    await client.assignUser(
        boardId: 2, stackId: 21, cardId: 201, userId: 'amy');
    await client.unassignUser(
        boardId: 2, stackId: 21, cardId: 201, userId: 'amy');

    expect(adapter.seen.first.method, 'PUT');
    expect(adapter.seen.first.uri.path,
        '/index.php/apps/deck/api/v1.0/boards/2/stacks/21/cards/201/assignUser');
    expect(adapter.seen.first.data, {'userId': 'amy'});
    expect(adapter.seen.last.uri.path,
        '/index.php/apps/deck/api/v1.0/boards/2/stacks/21/cards/201/unassignUser');
  });

  test('卡片 JSON 里的 assignedUsers 读成 uid 列表', () {
    final card = DeckCard.fromJson({
      'id': 201,
      'stackId': 21,
      'title': '补货',
      'assignedUsers': [
        {
          'id': 3,
          'participant': {'uid': 'amy', 'primaryKey': 'amy'},
          'cardId': 201,
        },
      ],
    });
    expect(card.assignedUsers, ['amy']);
    // copyWith 要能把负责人改掉，否则本地缓存更新不到。
    expect(card.copyWith(assignedUsers: const ['ianzhi']).assignedUsers,
        ['ianzhi']);
  });
}
