// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// 记录请求、回固定 JSON 的假适配器。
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
  test('附件列表走 v1.1，分享挂载的 file 类型也能读出来', () async {
    final adapter = _FakeAdapter([
      {
        'id': 11,
        'cardId': 45,
        'type': 'deck_file',
        'data': '报价单.xlsx',
        'extendedData': {'filesize': 2048},
      },
      {
        'id': 12,
        'cardId': 45,
        'type': 'file',
        'data': '报表.xlsx',
        'extendedData': {
          'path': '/我的资料/报表.xlsx',
          'filesize': 4096,
        },
      },
    ]);
    final client = _client(adapter);

    final items = await client.fetchAttachments(45, boardId: 2, stackId: 3);

    expect(
      adapter.last.uri.path,
      '/index.php/apps/deck/api/v1.1/boards/2/stacks/3/cards/45/attachments',
    );
    expect(items.map((a) => a.type), ['deck_file', 'file']);
    expect(items.map((a) => a.fileName), ['报价单.xlsx', '报表.xlsx']);
    expect(items.last.path, '/我的资料/报表.xlsx');
  });

  test('删分享挂载的附件：v1.1 路径里要带 type', () async {
    final adapter = _FakeAdapter({'id': 12, 'type': 'file'});
    final client = _client(adapter);

    await client.deleteAttachment(
      boardId: 2,
      stackId: 3,
      cardId: 45,
      attachmentId: 12,
      type: 'file',
    );

    expect(adapter.last.method, 'DELETE');
    expect(
      adapter.last.uri.path,
      '/index.php/apps/deck/api/v1.1/boards/2/stacks/3/cards/45/'
      'attachments/file/12',
    );
  });

  test('回收站里的看板不会出现在列表里', () async {
    final adapter = _FakeAdapter([
      {'id': 2, 'title': '亚马逊运营', 'deletedAt': 0},
      {'id': 6, 'title': 'zz-share-probe', 'deletedAt': 1797861584},
    ]);
    final client = _client(adapter);

    final boards = await client.fetchBoards();

    expect(boards.map((b) => b.id), [2]);
  });
}
