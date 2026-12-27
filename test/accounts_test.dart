// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('DeckSettings 多账号', () {
    DeckAccount account(String host, String user) => DeckAccount(
          id: DeckAccount.makeId(host, user),
          baseUrl: host,
          username: user,
          appPassword: 'pass-$user',
        );

    test('新增账号会激活，同 id 覆盖不重复', () {
      final a = account('https://a.example.com', 'alice');
      final b = account('https://b.example.com', 'bob');

      var settings = const DeckSettings().withAccount(a, activate: true);
      expect(settings.accounts.length, 1);
      expect(settings.active?.id, a.id);

      settings = settings.withAccount(b, activate: true);
      expect(settings.accounts.length, 2);
      expect(settings.active?.username, 'bob');

      // 同一个服务器 + 用户 = 同一个账号，只换密码。
      settings = settings.withAccount(
        a.copyWith(appPassword: 'new-pass'),
        activate: false,
      );
      expect(settings.accounts.length, 2);
      expect(
        settings.accounts.firstWhere((x) => x.id == a.id).appPassword,
        'new-pass',
      );
      expect(settings.active?.username, 'bob');
    });

    test('删掉当前账号会退回剩下的第一个', () {
      final a = account('https://a.example.com', 'alice');
      final b = account('https://b.example.com', 'bob');
      var settings = const DeckSettings()
          .withAccount(a, activate: true)
          .withAccount(b, activate: true);
      settings = settings.withoutAccount(b.id);
      expect(settings.accounts.map((x) => x.username), ['alice']);
      expect(settings.active?.username, 'alice');

      settings = settings.withoutAccount(a.id);
      expect(settings.accounts, isEmpty);
      expect(settings.active, isNull);
    });

    test('activeAccountId 失效时回落到第一个账号', () {
      final a = account('https://a.example.com', 'alice');
      final settings = DeckSettings(accounts: [a], activeAccountId: 'gone');
      expect(settings.active?.id, a.id);
    });

    test('JSON 往返保留每账号的 lastBoardId 与显示名', () {
      final a = account('https://a.example.com', 'alice')
          .copyWith(displayName: 'Alice Liddell', lastBoardId: 7);
      final settings = DeckSettings(accounts: [a], activeAccountId: a.id);
      final restored =
          DeckSettings.fromJson(jsonDecode(jsonEncode(settings.toJson())));
      expect(restored.accounts.single.displayName, 'Alice Liddell');
      expect(restored.accounts.single.lastBoardId, 7);
      expect(restored.active?.id, a.id);
      expect(restored.active?.label, 'Alice Liddell');
    });

    test('没有显示名时 label 退回用户名', () {
      final a = account('https://a.example.com', 'alice');
      expect(a.label, 'alice');
      expect(a.host, 'a.example.com');
    });
  });

  group('ConfigStore 迁移', () {
    test('旧的单账号配置迁成 accounts[0] 并删掉旧键', () async {
      SharedPreferences.setMockInitialValues({
        'flutter.nc_deck_config_v2': jsonEncode({
          'baseUrl': 'http://127.0.0.1:8899',
          'username': 'ianzhi',
          'appPassword': 'mock-pass',
          'lastBoardId': 3,
        }),
      });
      final store = ConfigStore();
      final settings = await store.load();
      expect(settings.accounts.length, 1);
      expect(settings.active?.username, 'ianzhi');
      expect(settings.active?.lastBoardId, 3);
      expect(settings.active?.id,
          DeckAccount.makeId('http://127.0.0.1:8899', 'ianzhi'));

      // SharedPreferences 在 macOS 上的真实键名带 flutter. 前缀，读写用不带前缀的名字。
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('nc_deck_config_v2'), isNull);
      expect(prefs.getString('nc_deck_settings_v3'), isNotNull);
    });

    test('空配置返回空账号表', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = await ConfigStore().load();
      expect(settings.hasAccounts, isFalse);
      expect(settings.active, isNull);
    });
  });

  group('账号相关 URL', () {
    test('头像地址带用户名与尺寸', () {
      final client = DeckClient(
        baseUrl: 'https://cloud.example.com',
        username: 'alice',
        appPassword: 'x',
      );
      expect(client.avatarUrl(size: 32),
          'https://cloud.example.com/index.php/avatar/alice/32');
    });

    test('Basic 认证头是 base64(user:appPassword)', () {
      final header = DeckClientBase.basicAuthHeader('alice', 'pass');
      expect(header, startsWith('Basic '));
      expect(
        utf8.decode(base64Decode(header.substring(6))),
        'alice:pass',
      );
    });
  });
}
