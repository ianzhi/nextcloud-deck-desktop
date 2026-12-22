// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// 只回一个固定 JSON 的假适配器：这里验的是「上传请求长什么样」和
/// 「响应怎么解析」，不需要真服务器。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body);

  final Map<String, dynamic> body;
  RequestOptions? seen;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen = options;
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

/// 回原始字节的假适配器：附件预览要的就是二进制，不能走 JSON。
class _BytesAdapter implements HttpClientAdapter {
  _BytesAdapter(this.bytes);

  final List<int> bytes;
  RequestOptions? seen;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen = options;
    return ResponseBody.fromBytes(
      bytes,
      200,
      headers: {
        Headers.contentTypeHeader: ['image/png'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('上传附件走 OCS 路由，multipart 带 type 与 file', () async {
    final adapter = _FakeAdapter({
      'ocs': {
        'meta': {'statuscode': 200, 'message': 'OK'},
        'data': {
          'id': 9,
          'cardId': 6,
          'type': 'deck_file',
          'data': 'notes.txt',
          'extendedData': {'filesize': 5, 'mimetype': 'text/plain'},
        },
      },
    });
    final dio = Dio()..httpClientAdapter = adapter;
    final client = DeckClient(
      baseUrl: 'https://pan.example.com',
      username: 'ianzhi',
      appPassword: 'secret',
      dio: dio,
    );

    final attachment = await client.uploadAttachment(
      boardId: 2,
      stackId: 3,
      cardId: 6,
      fileName: 'notes.txt',
      bytes: utf8.encode('hello'),
    );

    // Deck 1.19 的 v1.0 创建路由已经没了（405），只能走 v1.1 的板/列/卡路径。
    expect(
      adapter.seen!.uri.toString(),
      'https://pan.example.com/index.php/apps/deck/api/v1.1'
      '/boards/2/stacks/3/cards/6/attachments',
    );
    expect(adapter.seen!.method, 'POST');
    expect(adapter.seen!.data, isA<FormData>());
    final form = adapter.seen!.data as FormData;
    expect(form.fields.map((f) => f.key), contains('type'));
    expect(form.files.map((f) => f.key), contains('file'));
    expect(form.files.single.value.filename, 'notes.txt');

    expect(attachment.id, 9);
    expect(attachment.fileName, 'notes.txt');
    expect(attachment.size, 5);
  });

  test('响应把附件包在 attachment 里也能解析', () async {
    final adapter = _FakeAdapter({
      'ocs': {
        'meta': {'statuscode': 200},
        'data': {
          'attachment': {
            'id': 11,
            'cardId': 6,
            'type': 'deck_file',
            'data': 'shot.png',
            'extendedData': {'filesize': 12, 'mimetype': 'image/png'},
          },
        },
      },
    });
    final dio = Dio()..httpClientAdapter = adapter;
    final client = DeckClient(
      baseUrl: 'https://pan.example.com',
      username: 'ianzhi',
      appPassword: 'secret',
      dio: dio,
    );

    final attachment = await client.uploadAttachment(
      boardId: 2,
      stackId: 3,
      cardId: 6,
      fileName: 'shot.png',
      bytes: Uint8List.fromList([1, 2, 3]),
    );
    expect(attachment.id, 11);
    expect(attachment.isImage, isTrue);
  });

  test('下载附件走 v1.1 display，带认证拿原始字节', () async {
    final adapter = _BytesAdapter([1, 2, 3, 4]);
    final dio = Dio()..httpClientAdapter = adapter;
    final client = DeckClient(
      baseUrl: 'https://pan.example.com',
      username: 'ianzhi',
      appPassword: 'secret',
      dio: dio,
    );

    final bytes = await client.downloadAttachment(
      boardId: 2,
      stackId: 3,
      cardId: 6,
      attachmentId: 9,
      type: 'file',
    );

    expect(bytes, [1, 2, 3, 4]);
    expect(
      adapter.seen!.uri.toString(),
      'https://pan.example.com/index.php/apps/deck/api/v1.1'
      '/boards/2/stacks/3/cards/6/attachments/file/9',
    );
    // 走二进制模式，否则 Dio 会按文本解一遍。
    expect(adapter.seen!.responseType, ResponseType.bytes);
  });
}
