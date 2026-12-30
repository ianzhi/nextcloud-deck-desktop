// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const server = DeckAccount(
    id: 'https://example.com|bob',
    baseUrl: 'https://example.com',
    username: 'bob',
    appPassword: 'secret',
  );
  final local = DeckAccount.local(id: 'local:test-1', name: '我的空间');

  ProviderContainer containerWith(DeckAccount? active) {
    return ProviderContainer(overrides: [
      settingsProvider.overrideWith(
        (ref) async => DeckSettings(
          accounts: [
            if (active != null) active,
          ],
          activeAccountId: active?.id,
        ),
      ),
    ]);
  }

  test('服务器账号开放协作与同步能力，关闭尚未实现的本地附件/迁移', () async {
    final c = containerWith(server);
    addTearDown(c.dispose);
    await c.read(settingsProvider.future);

    final caps = c.read(accountCapabilitiesProvider);
    expect(caps.remoteWrites, isTrue);
    expect(caps.comments, isTrue);
    expect(caps.participants, isTrue);
    expect(caps.notifications, isTrue);
    expect(caps.calendarSync, isTrue);
    expect(caps.cloudAttachments, isTrue);
    // 本地附件暂存与迁移向导是后续阶段才打开的能力。
    expect(caps.localAttachments, isFalse);
    expect(caps.migration, isFalse);
    expect(caps.anyAttachments, isTrue);
  });

  test('本地空间关闭所有服务器能力，且没有任何网盘附件来源', () async {
    final c = containerWith(local);
    addTearDown(c.dispose);
    await c.read(settingsProvider.future);

    final caps = c.read(accountCapabilitiesProvider);
    expect(caps.remoteWrites, isFalse);
    expect(caps.comments, isFalse);
    expect(caps.participants, isFalse);
    expect(caps.notifications, isFalse);
    expect(caps.calendarSync, isFalse);
    expect(caps.cloudAttachments, isFalse);
    expect(caps.anyAttachments, isFalse);
  });

  test('未选择账号时保持服务器形态：真正请求由 client 空值守卫兜底', () async {
    final c = containerWith(null);
    addTearDown(c.dispose);
    await c.read(settingsProvider.future);

    final caps = c.read(accountCapabilitiesProvider);
    // 登录页之外不挂主壳；这里保持传统入口可见，避免简化测试/活动 id 失效
    // 的边缘态把所有入口隐藏。deckClient 为 null，写操作不会真的发出。
    expect(caps.remoteWrites, isTrue);
    expect(caps.comments, isTrue);
    expect(caps.participants, isTrue);
    expect(caps.notifications, isTrue);
    expect(caps.calendarSync, isTrue);
    expect(caps.cloudAttachments, isTrue);
  });
}
