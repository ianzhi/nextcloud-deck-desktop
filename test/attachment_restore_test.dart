// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// 恢复附件：上游文档写在 v1.0 组，新服务端 v1.1 也收了一份。这里核对
/// 「先试 v1.1，404/405 回落 v1.0」，以及附件列表不再吞掉软删项。
void main() {
  late HttpServer server;
  final seen = <String>[];
  late int v11Status;

  setUp(() async {
    seen.clear();
    v11Status = 404;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      seen.add('${req.method} ${req.uri.path}');
      await utf8.decoder.bind(req).join();
      req.response.headers.contentType = ContentType.json;

      if (req.method == 'GET' && req.uri.path.endsWith('/attachments')) {
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'status': 'ok', 'statuscode': 200},
            'data': [
              {
                'id': 1,
                'cardId': 9,
                'type': 'deck_file',
                'data': '报价单.pdf',
                'extendedData': {'filesize': 2048, 'mimetype': 'application/pdf'},
              },
              {
                'id': 2,
                'cardId': 9,
                'type': 'deck_file',
                'data': '旧图.png',
                'deletedAt': 1700000000,
                'extendedData': {'filesize': 1024, 'mimetype': 'image/png'},
              },
            ],
          },
        }));
      } else if (req.method == 'PUT' && req.uri.path.contains('/restore')) {
        final isV11 = req.uri.path.contains('/api/v1.1/');
        if (isV11 && v11Status != 200) {
          req.response.statusCode = v11Status;
          req.response.write(jsonEncode({'message': 'not here'}));
        } else {
          req.response.write(jsonEncode({
            'ocs': {
              'meta': {'status': 'ok', 'statuscode': 200},
              'data': {'id': 2},
            },
          }));
        }
      } else {
        req.response.statusCode = 404;
        req.response.write('{}');
      }
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  DeckClient makeClient() => DeckClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        username: 'ianzhi',
        appPassword: 'secret',
      );

  test('附件列表把软删项也带出来，由界面自己过滤', () async {
    final items = await makeClient().fetchAttachments(
      9,
      boardId: 3,
      stackId: 4,
    );
    expect(items.length, 2);
    expect(items.where((a) => a.isDeleted).single.id, 2);
  });

  test('v1.1 的 restore 404 时回落到 v1.0（路径不带 type）', () async {
    await makeClient().restoreAttachment(
      boardId: 3,
      stackId: 4,
      cardId: 9,
      attachmentId: 2,
      type: 'deck_file',
    );
    expect(seen, [
      'PUT /index.php/apps/deck/api/v1.1/boards/3/stacks/4/cards/9/attachments/deck_file/2/restore',
      'PUT /index.php/apps/deck/api/v1.0/boards/3/stacks/4/cards/9/attachments/2/restore',
    ]);
  });

  test('v1.1 直接成功就只发一次', () async {
    v11Status = 200;
    await makeClient().restoreAttachment(
      boardId: 3,
      stackId: 4,
      cardId: 9,
      attachmentId: 2,
    );
    expect(seen.single, startsWith('PUT /index.php/apps/deck/api/v1.1/'));
  });

  test('403 这种真错误不回落，直接抛给上层', () async {
    v11Status = 403;
    await expectLater(
      makeClient().restoreAttachment(
        boardId: 3,
        stackId: 4,
        cardId: 9,
        attachmentId: 2,
      ),
      throwsA(isA<DeckException>()
          .having((e) => e.statusCode, 'statusCode', 403)),
    );
    expect(seen.length, 1);
  });

  test('可用的附件有 isDeleted=false，界面上不该标成已删除', () {
    final item = DeckAttachment.fromJson({
      'id': 5,
      'cardId': 9,
      'type': 'deck_file',
      'data': 'x.txt',
    });
    expect(item.isDeleted, isFalse);
  });
}
