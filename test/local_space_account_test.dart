// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DeckAccount kind', () {
    test('旧版本 JSON 没有 kind 时回落为服务器账号', () {
      final a = DeckAccount.fromJson({
        'id': 'https://x|u',
        'baseUrl': 'https://x',
        'username': 'u',
        'appPassword': 'p',
        'displayName': 'U',
      });
      expect(a.kind, AccountKind.server);
      expect(a.isLocal, isFalse);
      expect(a.hasCredentials, isTrue);
      expect(a.color, isNull);
    });

    test('本地空间：无凭据、isLocal、颜色与 kind 可序列化往返', () {
      final local = DeckAccount.local(
        id: DeckAccount.localIdOf('1'),
        name: '个人',
        color: '5B5BD6',
      );
      expect(local.isLocal, isTrue);
      expect(local.hasCredentials, isFalse);
      expect(local.baseUrl, isEmpty);
      expect(local.label, '个人');

      final restored = DeckAccount.fromJson(local.toJson());
      expect(restored.kind, AccountKind.local);
      expect(restored.isLocal, isTrue);
      expect(restored.color, '5B5BD6');
      expect(restored.displayName, '个人');
      expect(restored.hasCredentials, isFalse);
    });

    test('copyWith 保留 kind 与 color，且身份不变', () {
      final local = DeckAccount.local(id: 'local:1', name: 'A', color: '111111');
      final renamed = local.copyWith(displayName: 'B', color: '222222');
      expect(renamed.id, local.id);
      expect(renamed.kind, AccountKind.local);
      expect(renamed.displayName, 'B');
      expect(renamed.color, '222222');
    });

    test('== 区分颜色与类型', () {
      final a = DeckAccount.local(id: 'local:1', name: 'A', color: '111111');
      final b = DeckAccount.local(id: 'local:1', name: 'A', color: '222222');
      expect(a == b, isFalse);
      expect(a.hashCode == b.hashCode, isFalse);
    });
  });

  group('DeckSettings 账号增删不丢全局设置', () {
    DeckSettings seeded() => const DeckSettings(
          accounts: [
            DeckAccount(
              id: 's1',
              baseUrl: 'https://x',
              username: 'u',
              appPassword: 'p',
            ),
          ],
          activeAccountId: 's1',
          calendarSync: true,
          logEnabled: false,
          lockEnabled: true,
          lockPasswordHash: 'pbkdf2-sha256\$1\$salt\$hash',
          lockBiometric: false,
        );

    test('withAccount 记住看板后保留锁屏/日历/日志设置', () {
      final settings = seeded();
      final updated = settings.withAccount(
        settings.accounts.single.copyWith(lastBoardId: 42),
      );
      expect(updated.accounts.single.lastBoardId, 42);
      expect(updated.lockEnabled, isTrue);
      expect(updated.lockPasswordHash, startsWith('pbkdf2'));
      expect(updated.lockBiometric, isFalse);
      expect(updated.calendarSync, isTrue);
      expect(updated.logEnabled, isFalse);
    });

    test('新增并激活本地空间后，全局设置仍保留且 active 切换', () {
      final settings = seeded();
      final local = DeckAccount.local(id: 'local:9', name: '本地');
      final updated = settings.withAccount(local, activate: true);
      expect(updated.activeAccountId, 'local:9');
      expect(updated.accounts, hasLength(2));
      expect(updated.lockPasswordHash, isNotNull);
      expect(updated.calendarSync, isTrue);
    });

    test('withoutAccount 删除当前账号后清空 active，并保留其他设置', () {
      final settings = seeded();
      final removed = settings.withoutAccount('s1');
      expect(removed.accounts, isEmpty);
      expect(removed.activeAccountId, isNull);
      expect(removed.lockEnabled, isTrue);
      expect(removed.lockPasswordHash, isNotNull);
    });

    test('删除非当前账号时 active 不变', () {
      final settings = seeded().withAccount(
        DeckAccount.local(id: 'local:1', name: 'L'),
        activate: true,
      );
      final removed = settings.withoutAccount('s1');
      expect(removed.activeAccountId, 'local:1');
      expect(removed.accounts.single.id, 'local:1');
      expect(removed.lockPasswordHash, isNotNull);
    });
  });
}
