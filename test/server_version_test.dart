// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/me_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 「关于」页要能看出服务端跑的是哪版 Nextcloud、哪版 Deck；
/// 拿不到就如实写「未获取」，不猜。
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
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

DeckClient _client(HttpClientAdapter adapter) {
  final dio = Dio()..httpClientAdapter = adapter;
  return DeckClient(
    baseUrl: 'https://pan.example.com',
    username: 'ianzhi',
    appPassword: 'secret',
    dio: dio,
  );
}

Map<String, Object?> _caps({
  String? nextcloud = '35.0.4',
  String? deck = '1.19.3',
}) =>
    {
      'ocs': {
        'meta': {'status': 'ok', 'statuscode': 200, 'message': 'OK'},
        'data': {
          if (nextcloud != null)
            'version': {
              'major': 35,
              'minor': 0,
              'micro': 4,
              'string': nextcloud,
            },
          'capabilities': {
            if (deck != null) 'deck': {'version': deck},
          },
        },
      },
    };

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('capabilities 解析', () {
    test('拿到 Nextcloud 与 Deck 两个版本号', () async {
      final adapter = _FakeAdapter(_caps());
      final versions = await _client(adapter).fetchServerVersions();

      expect(versions, isNotNull);
      expect(versions!.nextcloud, '35.0.4');
      expect(versions.deck, '1.19.3');
      // 走的是 OCS 的 capabilities 接口。
      expect(adapter.seen.single.path,
          endsWith('/ocs/v2.php/cloud/capabilities'));
    });

    test('没有 version.string 时用 major.minor.micro 拼', () async {
      final adapter = _FakeAdapter({
        'ocs': {
          'data': {
            'version': {'major': 30, 'minor': 0, 'micro': 2},
            'capabilities': {
              'deck': {'version': '1.13.0'},
            },
          },
        },
      });
      final versions = await _client(adapter).fetchServerVersions();
      expect(versions?.nextcloud, '30.0.2');
    });

    test('没装 Deck、或接口报错时返回 null，不当成错误', () async {
      final noDeck = _FakeAdapter(_caps(deck: null));
      expect((await _client(noDeck).fetchServerVersions())?.deck, isNull);

      final broken = _FakeAdapter({'ocs': {'data': null}});
      expect(await _client(broken).fetchServerVersions(), isNull);
    });
  });

  group('关于页', () {
    Future<void> pumpAbout(
      WidgetTester tester, {
      required ServerVersions? versions,
    }) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(overrides: [
        configStoreProvider.overrideWith((ref) => ConfigStore()),
        serverVersionsProvider.overrideWith((ref) async => versions),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: DeckStringsScope(
          strings: DeckStrings.forLocale(const Locale('zh')),
          child: const MaterialApp(home: MeAboutPage()),
        ),
      ));
      await tester.pumpAndSettle();
    }

    setUp(() {
      // 有账号才会去问服务端版本。
      SharedPreferences.setMockInitialValues({
        'nc_deck_settings_v3': jsonEncode(const DeckSettings(
          accounts: [
            DeckAccount(
              id: 'https://pan.example.com|ianzhi',
              baseUrl: 'https://pan.example.com',
              username: 'ianzhi',
              appPassword: 'secret',
            ),
          ],
          activeAccountId: 'https://pan.example.com|ianzhi',
        ).toJson()),
      });
    });

    testWidgets('列出 Nextcloud 与 Deck 的版本', (tester) async {
      await pumpAbout(
        tester,
        versions: const ServerVersions(nextcloud: '35.0.4', deck: '1.19.3'),
      );

      expect(find.text('Nextcloud'), findsOneWidget);
      expect(find.text('35.0.4'), findsOneWidget);
      expect(find.text('Deck'), findsOneWidget);
      expect(find.text('1.19.3'), findsOneWidget);
    });

    testWidgets('只拿到 Nextcloud 版本时，Deck 那行写「未获取」', (tester) async {
      await pumpAbout(
        tester,
        versions: const ServerVersions(nextcloud: '35.0.4'),
      );

      expect(find.text('35.0.4'), findsOneWidget);
      expect(find.text('未获取'), findsOneWidget);
    });

    testWidgets('完全拿不到时两行都是「未获取」，页面照常显示', (tester) async {
      await pumpAbout(tester, versions: null);

      expect(find.text('未获取'), findsNWidgets(2));
      // 版本、仓库、协议这些照旧。
      expect(find.text('版本'), findsOneWidget);
    });
  });
}
