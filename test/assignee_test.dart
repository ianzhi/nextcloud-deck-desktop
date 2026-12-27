// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body);

  final Object body;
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
      200,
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
  test('可指派成员来自看板详情的 users/acl/owner，而不是独立接口', () {
    final board = DeckBoard.fromJson({
      'id': 2,
      'owner': {'uid': 'ianzhi', 'displayname': 'Ian'},
      'users': [
        // 服务端在 users 里给 owner 的 owner 标记可能是 false，要按 owner 修正。
        {'primaryKey': 'ianzhi', 'uid': 'ianzhi', 'displayname': 'Ian'},
        {'primaryKey': 'amy', 'uid': 'amy', 'displayname': ''},
      ],
      'acl': [
        {
          'id': 1,
          'type': 0,
          'owner': false,
          'participant': {'uid': 'bob', 'displayname': 'Bob'},
        },
        // 组是共享主体，不能直接指派成卡片负责人，应被过滤。
        {
          'id': 2,
          'type': 1,
          'owner': false,
          'participant': {'uid': 'staff', 'displayname': 'Staff'},
        },
      ],
    });

    final participants = board.assignableParticipants;
    expect(participants.map((p) => p.uid), ['ianzhi', 'amy', 'bob']);
    final byUid = {for (final p in participants) p.uid: p};
    expect(byUid['ianzhi']!.displayName, 'Ian');
    expect(byUid['ianzhi']!.owner, isTrue);
    // 没有 displayname 时回落到 uid，不要显示成空白。
    expect(byUid['amy']!.displayName, 'amy');
    expect(byUid.containsKey('staff'), isFalse);
  });

  test('owner 不在 users/acl 里时也补进候选', () {
    final board = DeckBoard.fromJson({
      'id': 3,
      'owner': {'uid': 'solo', 'displayname': 'Solo'},
      'users': <dynamic>[],
      'acl': <dynamic>[],
    });

    final participants = board.assignableParticipants;
    expect(participants.single.uid, 'solo');
    expect(participants.single.owner, isTrue);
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
