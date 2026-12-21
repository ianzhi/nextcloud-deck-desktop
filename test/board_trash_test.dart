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

  RequestOptions get last => seen.last;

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

DeckClient _client(_FakeAdapter adapter) {
  final dio = Dio()..httpClientAdapter = adapter;
  return DeckClient(
    baseUrl: 'https://pan.example.com',
    username: 'ianzhi',
    appPassword: 'secret',
    dio: dio,
  );
}

void main() {
  test('回收站看板与正常看板分开返回', () async {
    final adapter = _FakeAdapter([
      {'id': 2, 'title': '亚马逊运营', 'color': '0082C9', 'deletedAt': 0},
      {'id': 3, 'title': '删掉的那块', 'color': 'FF0000', 'deletedAt': 1797861584},
      {'id': 4, 'title': '别人删的', 'deletedAt': '1797862000'},
    ]);
    final client = _client(adapter);

    final live = await client.fetchBoards();
    expect(live.map((b) => b.id), [2]);

    final trashed = await client.fetchDeletedBoards();
    expect(trashed.map((b) => b.id), [4, 3]);
    expect(trashed.first.deletedAt, isNotNull);
    expect(trashed.first.title, '别人删的');
  });

  test('恢复看板打 undo_delete', () async {
    final adapter = _FakeAdapter({'id': 3, 'title': '回来吧'});
    final client = _client(adapter);

    await client.restoreBoard(3);

    expect(adapter.last.method, 'POST');
    expect(
      adapter.last.uri.toString(),
      'https://pan.example.com/index.php/apps/deck/api/v1.0/boards/3/undo_delete',
    );
  });

  test('deletedAt 能往返缓存', () {
    final board = DeckBoard(
      id: 9,
      title: '缓存里的回收站',
      deletedAt: DateTime.fromMillisecondsSinceEpoch(1797861584000),
    );
    final json = board.toJson();
    expect(json['deletedAt'], 1797861584);

    final back = DeckBoard.fromJson(json);
    expect(back.deletedAt?.millisecondsSinceEpoch, 1797861584000);

    expect(DeckBoard.fromJson({'id': 1, 'title': 'x'}).deletedAt, isNull);
  });
}
