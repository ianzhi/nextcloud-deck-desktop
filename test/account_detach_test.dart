// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 「退出但保留本机数据」的核心不变量：
/// - 退出只是清空密码，账号类型仍是服务器账号（不能翻成本机空间，
///   否则退出期间的新写入不会进入同步队列，重登后无法续传）；
/// - 账号 id、看板选择、显示名、本地库与待发队列全部保留；
/// - 重新登录同一账号后原地恢复，队列仍在，等待 flush。
void main() {
  const baseUrl = 'https://cloud.example.com';
  const username = 'alice';
  final id = DeckAccount.makeId(baseUrl, username);

  DeckAccount online({String password = 'secret', int? lastBoardId = 7}) {
    return DeckAccount(
      id: id,
      baseUrl: baseUrl,
      username: username,
      appPassword: password,
      displayName: 'Alice',
      lastBoardId: lastBoardId,
      kind: AccountKind.server,
    );
  }

  group('退出保留的账号模型', () {
    test('清空密码后是「待重连」副本，但仍是 server 类型且身份不变', () {
      final detached = online().copyWith(appPassword: '');

      expect(detached.appPassword, isEmpty);
      expect(detached.hasCredentials, isFalse);
      expect(detached.isOfflineCopy, isTrue);
      expect(detached.needsReauth, isTrue);

      // 关键：不能翻成 AccountKind.local。
      expect(detached.kind, AccountKind.server);
      expect(detached.isLocal, isFalse);

      // 身份与本地状态保留，重登后回到原来的库与看板。
      expect(detached.id, id);
      expect(detached.baseUrl, baseUrl);
      expect(detached.username, username);
      expect(detached.lastBoardId, 7);
      expect(detached.displayName, 'Alice');
    });

    test('纯本机空间没有服务器地址，不算待重连副本', () {
      final local = DeckAccount.local(id: 'local:1', name: '本机');
      expect(local.isOfflineCopy, isFalse);
      expect(local.needsReauth, isFalse);
    });

    test('重登同一账号：凭证与 server 类型复位，本地字段保留', () {
      final detached = online().copyWith(appPassword: '');
      final relogged = detached.copyWith(
        appPassword: 'new-token',
        kind: AccountKind.server,
      );

      expect(relogged.hasCredentials, isTrue);
      expect(relogged.isOfflineCopy, isFalse);
      expect(relogged.needsReauth, isFalse);
      expect(relogged.kind, AccountKind.server);
      expect(relogged.id, id);
      expect(relogged.lastBoardId, 7);
      expect(relogged.displayName, 'Alice');
    });

    test('copyWith 不传 kind 时保留原类型', () {
      final detached = online().copyWith(appPassword: '');
      expect(
          detached.copyWith(displayName: 'Alice 2').kind, AccountKind.server);

      final local = DeckAccount.local(id: 'local:9', name: '空间');
      expect(local.copyWith(displayName: '改名').kind, AccountKind.local);
    });
  });

  group('退出不删库、不清待发队列', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('deck-detach');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('退出与重登前后，按同一账号 id 读到同一份队列', () async {
      final store = LocalStore(accountId: id, root: dir);
      await store.enqueue(PendingOp(
        method: 'POST',
        path: '/boards/1/stacks/2/cards',
        createdAt: DateTime.now(),
        body: const {'title': '退出前写的卡片'},
      ));
      expect((await store.readQueue()).length, 1);

      // 模拟 detachAccount：只改密码，id 不变，因此库目录不变。
      final detached = online().copyWith(appPassword: '');
      final detachedStore = LocalStore(accountId: detached.id, root: dir);
      final duringLogout = await detachedStore.readQueue();
      expect(duringLogout.length, 1);
      expect(duringLogout.single.path, '/boards/1/stacks/2/cards');
      expect(duringLogout.single.body!['title'], '退出前写的卡片');

      // 重登后仍命中同一个库，队列等待同步。
      final relogged =
          detached.copyWith(appPassword: 'new-token', kind: AccountKind.server);
      final reloginStore = LocalStore(accountId: relogged.id, root: dir);
      expect((await reloginStore.readQueue()).length, 1);
    });
  });

  group('退出状态持久化', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('保存空密码后重新加载：同一 server 账号、无凭证、看板选择保留', () async {
      final config = ConfigStore();
      final initial = DeckSettings(accounts: [online()], activeAccountId: id);
      await config.save(initial);

      // 与 AccountActions.detachAccount 相同的持久化变换。
      final loaded = await config.load();
      final detached = loaded.accounts.single.copyWith(appPassword: '');
      await config.save(loaded.withAccount(detached));

      final reloaded = await config.load();
      expect(reloaded.activeAccountId, id);
      final account = reloaded.accounts.single;
      expect(account.id, id);
      expect(account.kind, AccountKind.server);
      expect(account.appPassword, isEmpty);
      expect(account.isOfflineCopy, isTrue);
      expect(account.lastBoardId, 7);
      expect(account.displayName, 'Alice');
    });
  });
}
