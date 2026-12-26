// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ACL：路径、请求体档位、type 映射、403 映射，以及 sharees 的候选解析。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HttpServer server;
  late ProviderContainer container;
  late List<({String method, String path, Map<String, dynamic>? body})> calls;

  final aclJson = [
    {
      'id': 1,
      'type': 0,
      'permissionEdit': true,
      'permissionShare': false,
      'permissionManage': false,
      'owner': false,
      'participant': {'uid': 'bob', 'displayname': 'Bob'},
    },
    {
      'id': 2,
      'type': 7,
      'permissionEdit': false,
      'permissionShare': true,
      'permissionManage': false,
      'owner': false,
      'participant': {'uid': 'circle-1', 'displayname': 'Design'},
    },
  ];

  Future<void> startServer({int status = 200}) async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final raw = await utf8.decoder.bind(req).join();
      calls.add((
        method: req.method,
        path: req.uri.path,
        body: raw.isEmpty ? null : jsonDecode(raw) as Map<String, dynamic>,
      ));
      req.response.statusCode = status;
      req.response.headers.contentType = ContentType.json;
      if (req.uri.path.contains('sharees')) {
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'statuscode': 200},
            'data': {
              'users': [
                {
                  'label': 'Bob',
                  'value': {'shareType': 0, 'shareWith': 'bob'}
                }
              ],
              'groups': [
                {
                  'label': 'Team',
                  'value': {'shareType': 1, 'shareWith': 'team'}
                }
              ],
              'circles': [
                {
                  'label': 'Design',
                  'value': {'shareType': 7, 'shareWith': 'circle-1'}
                }
              ],
            },
          },
        }));
      } else if (status >= 400) {
        req.response.write(jsonEncode({
          'ocs': {
            'meta': {'statuscode': status, 'message': 'forbidden'}
          }
        }));
      } else if (req.uri.path.endsWith('/acl') ||
          req.uri.path.contains('/acl/')) {
        req.response.write(jsonEncode(aclJson));
      } else {
        req.response.write(jsonEncode({'id': 7, 'title': 'Sprint'}));
      }
      await req.response.close();
    });
  }

  setUp(() async {
    HttpOverrides.global = null;
    calls = [];
    await startServer();

    final account = DeckAccount(
      id: 'http://127.0.0.1:${server.port}|ianzhi',
      baseUrl: 'http://127.0.0.1:${server.port}',
      username: 'ianzhi',
      appPassword: 'secret',
    );
    SharedPreferences.setMockInitialValues({
      'nc_deck_settings_v3': jsonEncode(
        DeckSettings(accounts: [account], activeAccountId: account.id)
            .toJson(),
      ),
    });
    container = ProviderContainer();
    await container.read(settingsProvider.future);
  });

  tearDown(() async {
    container.dispose();
    await server.close(force: true);
  });

  test('加成员：POST /boards/7/acl，type 写整数、默认只有编辑权', () async {
    final client = container.read(deckClientProvider)!;
    final acl = await client.addBoardAcl(
      boardId: 7,
      type: DeckAclType.circle,
      participant: 'circle-1',
    );

    final call = calls.last;
    expect(call.method, 'POST');
    expect(call.path, '/index.php/apps/deck/api/v1.0/boards/7/acl');
    expect(call.body, {
      'type': 7,
      'participant': 'circle-1',
      'permissionEdit': true,
      'permissionShare': false,
      'permissionManage': false,
    });
    // 响应是整块板的 ACL，解析回来两条，类型也能对上。
    expect(acl.map((a) => a.participantUid), ['bob', 'circle-1']);
    expect(acl.last.type, DeckAclType.circle);
  });

  test('改权限：PUT 只发三个开关，不发 type/participant', () async {
    final client = container.read(deckClientProvider)!;
    await client.updateBoardAcl(
      boardId: 7,
      aclId: 1,
      permissionEdit: true,
      permissionShare: true,
      permissionManage: true,
    );

    final call = calls.last;
    expect(call.method, 'PUT');
    expect(call.path, '/index.php/apps/deck/api/v1.0/boards/7/acl/1');
    expect(call.body, {
      'permissionEdit': true,
      'permissionShare': true,
      'permissionManage': true,
    });
  });

  test('删成员：DELETE 后返回剩余 ACL', () async {
    final client = container.read(deckClientProvider)!;
    final acl = await client.deleteBoardAcl(boardId: 7, aclId: 1);

    final call = calls.last;
    expect(call.method, 'DELETE');
    expect(call.path, '/index.php/apps/deck/api/v1.0/boards/7/acl/1');
    expect(acl, hasLength(2));
  });

  test('sharees：三段候选合并，value.shareWith 当 participant', () async {
    final client = container.read(deckClientProvider)!;
    final sharees = await client.searchSharees('bo');

    expect(sharees.map((s) => s.value), ['bob', 'team', 'circle-1']);
    expect(sharees.map((s) => s.type), [
      DeckAclType.user,
      DeckAclType.group,
      DeckAclType.circle,
    ]);
    final call = calls.last;
    expect(call.path, '/ocs/v2.php/apps/files_sharing/api/v1/sharees');
  });

  test('403 映射成可读错误，动作层返回 false', () async {
    await server.close(force: true);
    await startServer(status: 403);

    final client = container.read(deckClientProvider)!;
    await expectLater(
      client.addBoardAcl(
          boardId: 7, type: DeckAclType.user, participant: 'bob'),
      throwsA(isA<DeckException>()),
    );

    final actions = container.read(deckActionsProvider);
    expect(
      await actions.addBoardMember(
        const DeckBoard(id: 7, title: 'Sprint'),
        const DeckSharee(label: 'Bob', value: 'bob'),
      ),
      isFalse,
    );
    expect(container.read(panelErrorProvider), isNotNull);
  });
}
