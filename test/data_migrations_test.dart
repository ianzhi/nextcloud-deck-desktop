// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/schema_migrations.dart';
import 'package:flutter_nc_deck/src/core/secret_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('本地数据版本迁移', () {
    late Directory support;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      support = await Directory.systemTemp.createTemp('deck-migrations-');
    });

    tearDown(() async {
      if (await support.exists()) await support.delete(recursive: true);
    });

    test('没有版本号的老数据从 0 跑到当前版本', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'nc_deck_config_v2',
        jsonEncode({
          'baseUrl': 'https://cloud.example.com',
          'username': 'alice',
          'appPassword': 'secret',
          'lastBoardId': 7,
        }),
      );

      final secrets = MemorySecretStore();
      final report = await runDataMigrations(
        prefs: prefs,
        secrets: secrets,
        supportDir: support,
      );

      expect(report.from, 0);
      expect(report.to, deckDataVersion);
      expect(report.applied.length, deckDataVersion);
      expect(prefs.getInt(deckDataVersionKey), deckDataVersion);

      // 老的单账号配置变成账号列表，并且老键被清掉。
      final raw = prefs.getString('nc_deck_settings_v3');
      expect(raw, isNotNull);
      final settings =
          DeckSettings.fromJson(jsonDecode(raw!) as Map<String, dynamic>);
      expect(settings.accounts.single.username, 'alice');
      expect(settings.accounts.single.lastBoardId, 7);
      expect(prefs.getString('nc_deck_config_v2'), isNull);

      // 密码随配置保存（v4 起不再进钥匙串），钥匙串里什么也没写。
      expect(settings.accounts.single.appPassword, 'secret');
      expect(
        await secrets.read(ConfigStore.secretKeyFor(settings.accounts.single.id)),
        isNull,
      );
    });

    test('已经有 v3 配置时只补版本号，不动账号', () async {
      final prefs = await SharedPreferences.getInstance();
      final settings = DeckSettings(
        accounts: [
          const DeckAccount(
            id: 'https://a.example.com|bob',
            baseUrl: 'https://a.example.com',
            username: 'bob',
            appPassword: '',
          ),
        ],
        activeAccountId: 'https://a.example.com|bob',
      );
      await prefs.setString(
        'nc_deck_settings_v3',
        jsonEncode(settings.toJson()),
      );

      final report = await runDataMigrations(
        prefs: prefs,
        secrets: MemorySecretStore(),
        supportDir: support,
      );

      expect(report.to, deckDataVersion);
      final after = DeckSettings.fromJson(
        jsonDecode(prefs.getString('nc_deck_settings_v3')!)
            as Map<String, dynamic>,
      );
      expect(after.accounts.single.username, 'bob');
    });

    test('旧缓存没有格式标记就整块重建，并写下标记', () async {
      final prefs = await SharedPreferences.getInstance();
      final cacheRoot = Directory('${support.path}/deck-cache');
      final accountDir = Directory('${cacheRoot.path}/https___pan_example_cn_ianzhi');
      await accountDir.create(recursive: true);
      await File('${accountDir.path}/boards.json').writeAsString('{"boards":[]}');
      // 还没发出去的离线操作不是副本，重建缓存时必须留住。
      await File('${accountDir.path}/queue.json').writeAsString(jsonEncode({
        'ops': [
          {
            'method': 'PUT',
            'path': '/boards/1/stacks/2/cards/3',
            'body': {'title': '离线改的标题'},
          },
        ],
      }));

      await runDataMigrations(
        prefs: prefs,
        secrets: MemorySecretStore(),
        supportDir: support,
      );

      // 旧文件导入后就地改名，队列里的真实改动进了 cache.db。
      expect(await File('${accountDir.path}/boards.json').exists(), isFalse);
      expect(await File('${accountDir.path}/queue.json.bak').exists(), isTrue);
      final store = LocalStore(accountId: accountDir.path, root: accountDir);
      final ops = await store.readQueue();
      await store.close();
      expect(ops.single.path, '/boards/1/stacks/2/cards/3');
      expect(ops.single.body!['title'], '离线改的标题');

      final meta = jsonDecode(
        await File('${cacheRoot.path}/meta.json').readAsString(),
      ) as Map<String, dynamic>;
      expect(meta['format'], deckCacheFormat);
    });

    test('已有当前格式的缓存不会被删', () async {
      final prefs = await SharedPreferences.getInstance();
      final cacheRoot = Directory('${support.path}/deck-cache');
      final accountDir = Directory('${cacheRoot.path}/acct');
      await accountDir.create(recursive: true);
      await File('${cacheRoot.path}/meta.json')
          .writeAsString(jsonEncode({'format': deckCacheFormat}));

      await runDataMigrations(
        prefs: prefs,
        secrets: MemorySecretStore(),
        supportDir: support,
      );

      expect(await accountDir.exists(), isTrue);
    });

    test('数据版本比应用新时什么都不动', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(deckDataVersionKey, deckDataVersion + 1);
      await prefs.setString(
        'nc_deck_config_v2',
        jsonEncode({'baseUrl': 'https://x.example.com', 'username': 'x'}),
      );

      final report = await runDataMigrations(
        prefs: prefs,
        secrets: MemorySecretStore(),
        supportDir: support,
      );

      expect(report.tooNew, isTrue);
      expect(report.applied, isEmpty);
      // 老键原封不动，留给用户升级后再迁移。
      expect(prefs.getString('nc_deck_config_v2'), isNotNull);
      expect(prefs.getInt(deckDataVersionKey), deckDataVersion + 1);
    });

    test('重复跑不会重复改数据', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'nc_deck_config_v2',
        jsonEncode({
          'baseUrl': 'https://cloud.example.com',
          'username': 'alice',
          'appPassword': 'secret',
        }),
      );
      final secrets = MemorySecretStore();

      await runDataMigrations(prefs: prefs, secrets: secrets, supportDir: support);
      final first = prefs.getString('nc_deck_settings_v3');

      final again =
          await runDataMigrations(prefs: prefs, secrets: secrets, supportDir: support);

      expect(again.changed, isFalse);
      expect(prefs.getString('nc_deck_settings_v3'), first);
    });

    test('钥匙串读不出来时保留空密码并给出提示', () async {
      final prefs = await SharedPreferences.getInstance();
      // v3 时代：密码在钥匙串，配置里只有账号。
      await prefs.setString(
        'nc_deck_settings_v3',
        jsonEncode(const DeckSettings(
          accounts: [
            DeckAccount(
              id: 'https://cloud.example.com|alice',
              baseUrl: 'https://cloud.example.com',
              username: 'alice',
              appPassword: '',
            ),
          ],
          activeAccountId: 'https://cloud.example.com|alice',
        ).toJson()),
      );
      await prefs.setInt(deckDataVersionKey, 3);

      final report = await runDataMigrations(
        prefs: prefs,
        secrets: _BrokenSecretStore(),
        supportDir: support,
      );

      expect(report.to, deckDataVersion);
      expect(report.warnings, isNotEmpty);
      // 迁移没成功也不阻塞启动，用户下次登录时重新填密码即可。
      final after = DeckSettings.fromJson(
        jsonDecode(prefs.getString('nc_deck_settings_v3')!)
            as Map<String, dynamic>,
      );
      expect(after.accounts.single.appPassword, isEmpty);
    });

    test('v3 的钥匙串密码会搬回配置并删掉旧条目', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'nc_deck_settings_v3',
        jsonEncode(const DeckSettings(
          accounts: [
            DeckAccount(
              id: 'https://cloud.example.com|alice',
              baseUrl: 'https://cloud.example.com',
              username: 'alice',
              appPassword: '',
            ),
          ],
          activeAccountId: 'https://cloud.example.com|alice',
          language: DeckLanguage.zh,
        ).toJson()),
      );
      await prefs.setInt(deckDataVersionKey, 3);

      final secrets = MemorySecretStore();
      await secrets.write(
        ConfigStore.secretKeyFor('https://cloud.example.com|alice'),
        'from-keychain',
      );

      final report = await runDataMigrations(
        prefs: prefs,
        secrets: secrets,
        supportDir: support,
      );

      expect(report.to, deckDataVersion);
      expect(report.applied, contains('应用密码从钥匙串搬回配置'));
      final after = DeckSettings.fromJson(
        jsonDecode(prefs.getString('nc_deck_settings_v3')!)
            as Map<String, dynamic>,
      );
      expect(after.accounts.single.appPassword, 'from-keychain');
      expect(after.language, DeckLanguage.zh, reason: '迁移不能丢语言偏好');
      // 搬回来之后旧条目要删掉，免得继续弹钥匙串授权。
      expect(
        await secrets.read(
            ConfigStore.secretKeyFor('https://cloud.example.com|alice')),
        isNull,
      );
    });
  });
}

/// 永远写不进去的钥匙串，用来验证兜底路径。
class _BrokenSecretStore implements SecretStore {
  @override
  String? get lastError => '钥匙串不可用';

  @override
  bool get isSecure => false;

  @override
  Future<void> delete(String key) async {}

  @override
  Future<String?> read(String key) async =>
      throw const FileSystemException('keychain denied');

  @override
  Future<void> write(String key, String value) async =>
      throw const FileSystemException('keychain unavailable');
}
