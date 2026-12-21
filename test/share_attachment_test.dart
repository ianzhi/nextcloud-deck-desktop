// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// 只回一个固定 JSON 的假适配器：验的是「请求怎么发」和「错误怎么读」。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body, {this.status = 200});

  final Map<String, dynamic> body;
  final int status;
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
      status,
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
  test('挂网盘文件：走 files_sharing，shareType=12，shareWith 是卡片 id', () async {
    final adapter = _FakeAdapter({
      'ocs': {
        'meta': {'statuscode': 200, 'message': 'OK'},
        'data': {'id': 77},
      },
    });
    final client = _client(adapter);

    // 传不带前导斜杠的路径，客户端要补上：分享接口只认绝对路径。
    await client.shareFileWithCard(cardId: 42, path: 'Docs/报表.xlsx');

    final seen = adapter.seen!;
    expect(seen.method, 'POST');
    expect(
      seen.uri.path,
      '/ocs/v2.php/apps/files_sharing/api/v1/shares',
    );
    expect(seen.uri.queryParameters['format'], 'json');
    expect(seen.headers['OCS-APIRequest'], 'true');
    expect(seen.data, {
      'path': '/Docs/报表.xlsx',
      'shareType': 12,
      'shareWith': '42',
    });
  });

  test('服务器拒绝时把它的原话抛出来，而不是只给状态码', () async {
    final adapter = _FakeAdapter(
      {
        'ocs': {
          'meta': {
            'statuscode': 403,
            'message': 'Sharing is not allowed for this file',
          },
          'data': [],
        },
      },
      status: 403,
    );
    final client = _client(adapter);

    await expectLater(
      client.shareFileWithCard(cardId: 42, path: 'Docs/a.txt'),
      throwsA(
        isA<DeckException>().having(
          (e) => e.message,
          'message',
          'Sharing is not allowed for this file',
        ),
      ),
    );
  });
}
