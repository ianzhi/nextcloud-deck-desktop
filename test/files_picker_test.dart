// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_nc_deck/src/core/nextcloud_files.dart';
import 'package:flutter_nc_deck/src/i18n/strings_zh.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/files_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 服务器真实返回的 multistatus 长这样（带 d: 前缀、目录排在前面、自己也在里面）。
const _propfind = '''<?xml version="1.0"?>
<d:multistatus xmlns:d="DAV:" xmlns:s="http://sabredav.org/ns" xmlns:oc="http://owncloud.org/ns" xmlns:nc="http://nextcloud.org/ns">
  <d:response>
    <d:href>/remote.php/dav/files/ianzhi/Docs/</d:href>
    <d:propstat>
      <d:prop>
        <d:displayname>Docs</d:displayname>
        <d:resourcetype><d:collection/></d:resourcetype>
        <d:getcontenttype>httpd/unix-directory</d:getcontenttype>
      </d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/remote.php/dav/files/ianzhi/Docs/%E6%8A%A5%E8%A1%A8.xlsx</d:href>
    <d:propstat>
      <d:prop>
        <d:displayname>报表.xlsx</d:displayname>
        <d:resourcetype/>
        <d:getcontentlength>2048</d:getcontentlength>
        <d:getcontenttype>application/vnd.ms-excel</d:getcontenttype>
        <d:getlastmodified>Mon, 21 Dec 2026 02:30:00 GMT</d:getlastmodified>
      </d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/remote.php/dav/files/ianzhi/图片/</d:href>
    <d:propstat>
      <d:prop>
        <d:displayname>图片</d:displayname>
        <d:resourcetype><d:collection/></d:resourcetype>
      </d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/remote.php/dav/files/ianzhi/aaa.txt</d:href>
    <d:propstat>
      <d:prop>
        <d:displayname>aaa.txt</d:displayname>
        <d:resourcetype/>
        <d:getcontentlength>12</d:getcontentlength>
      </d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
</d:multistatus>''';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body, {this.status = 200, this.contentType});

  final String body;
  final int status;
  final String? contentType;
  RequestOptions? seen;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen = options;
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: [
          contentType ?? 'application/xml; charset=utf-8',
        ],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

NextcloudFiles _client(_FakeAdapter adapter) {
  final dio = Dio()..httpClientAdapter = adapter;
  return NextcloudFiles(
    baseUrl: 'https://pan.example.com',
    username: 'ianzhi',
    appPassword: 'secret',
    dio: dio,
  );
}

/// 直接把子类当假实现：只覆盖网络方法，解析与拼接仍走真代码。
class _FakeFiles extends NextcloudFiles {
  _FakeFiles()
      : super(
            baseUrl: 'https://pan.example.com',
            username: 'ianzhi',
            appPassword: 'x');

  final List<String> listed = [];

  @override
  Future<List<NcEntry>> list(String path) async {
    listed.add(path);
    if (path.isEmpty) {
      return const [
        NcEntry(name: 'Docs', path: 'Docs', isFolder: true),
        NcEntry(name: 'note.txt', path: 'note.txt', isFolder: false, size: 12),
      ];
    }
    return [
      NcEntry(
          name: '报表.xlsx', path: '$path/报表.xlsx', isFolder: false, size: 2048),
    ];
  }

  @override
  Future<Uint8List> download(String path) async =>
      Uint8List.fromList([1, 2, 3]);
}

void main() {
  test('PROPFIND 解析：目录在前、文件带大小、路径解码、自己不出现', () async {
    final adapter = _FakeAdapter(_propfind);
    final files = _client(adapter);

    final items = await files.list('');

    expect(adapter.seen!.method, 'PROPFIND');
    expect(adapter.seen!.headers['Depth'], '1');
    expect(
      adapter.seen!.uri.toString(),
      'https://pan.example.com/remote.php/dav/files/ianzhi/',
    );

    // 前两个是文件夹（按名字排），文件按 a→z，自己那条被过滤掉。
    expect(items.length, 4);
    expect(items[0].name, 'Docs');
    expect(items[0].isFolder, isTrue);
    expect(items[1].name, '图片');
    expect(items[1].isFolder, isTrue);
    expect(items[2].name, 'aaa.txt');
    expect(items[3].name, '报表.xlsx');
    expect(items[3].path, 'Docs/报表.xlsx');
    expect(items[3].size, 2048);
    expect(items[3].isFolder, isFalse);
    expect(items[3].mimeType, 'application/vnd.ms-excel');
    expect(items[3].modifiedAt, isNotNull);
  });

  test('进入子目录：路径逐段编码，中文不炸', () async {
    final adapter = _FakeAdapter(_propfind);
    final files = _client(adapter);

    await files.list('Docs');
    expect(
      adapter.seen!.uri.toString(),
      'https://pan.example.com/remote.php/dav/files/ianzhi/Docs/',
    );

    await files.list('图片/2026');
    expect(
      adapter.seen!.uri.toString(),
      'https://pan.example.com/remote.php/dav/files/ianzhi/'
      '%E5%9B%BE%E7%89%87/2026/',
    );
  });

  test('401 给出可读的权限提示，不是乱码', () async {
    final adapter = _FakeAdapter('', status: 401);
    final files = _client(adapter);
    await expectLater(
      files.list(''),
      throwsA(
        isA<Exception>().having(
          (e) => e.toString(),
          'message',
          contains('应用密码'),
        ),
      ),
    );
  });

  testWidgets('选择器：列根目录、进子目录、点文件返回它', (tester) async {
    final fake = _FakeFiles();
    final container = ProviderContainer(overrides: [
      filesBrowserProvider.overrideWithValue(fake),
    ]);
    addTearDown(container.dispose);

    NcEntry? picked;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: DeckStringsScope(
          strings: const ZhStrings(),
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async {
                      picked = await showNextcloudFilePicker(context, ref);
                    },
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Docs'), findsOneWidget);
    expect(find.text('note.txt'), findsOneWidget);

    // 进子目录：标题栏的上级按钮此时才出现。
    await tester.tap(find.text('Docs'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(fake.listed, contains('Docs'));
    expect(find.text('报表.xlsx'), findsOneWidget);

    await tester.tap(find.text('报表.xlsx'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(picked, isNotNull);
    expect(picked!.path, 'Docs/报表.xlsx');
    expect(picked!.name, '报表.xlsx');
  });
}
