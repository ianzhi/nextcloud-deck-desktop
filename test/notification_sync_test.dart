// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/notification_sync.dart';
import 'package:flutter_nc_deck/src/core/server_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// 假客户端：不联网，只按脚本吐通知。
class _FakeClient extends DeckClient {
  _FakeClient()
      : super(
            baseUrl: 'https://nc.example.com',
            username: 'ianzhi',
            appPassword: 'x');

  NotificationFeed next = const NotificationFeed();

  @override
  Future<PushEndpoints?> fetchPushEndpoints() async => null;

  @override
  Future<NotificationFeed> fetchNotifications({String? etag}) async => next;
}

ServerNotification _n(int id) => ServerNotification(
      id: id,
      app: 'deck',
      datetime: DateTime(2026, 12, 22),
      subject: '通知 $id',
      message: '',
      link: 'https://nc.example.com/index.php/apps/deck/board/2/card/$id',
    );

void main() {
  test('第一次只记账不弹，之后只弹新增的', () async {
    final client = _FakeClient();
    final store = MemorySeenStore();
    final fired = <List<int>>[];
    final sync = NotificationSync(
      client: client,
      seenStore: store,
      onNew: (fresh) => fired.add(fresh.map((n) => n.id).toList()),
    );

    client.next = NotificationFeed(items: [_n(1), _n(2)]);
    await sync.poll();
    expect(fired, isEmpty, reason: '历史通知不该刷屏');
    expect(await store.load(), {1, 2});

    // 服务器没变：304，什么都不发生。
    client.next = const NotificationFeed(notModified: true);
    await sync.poll();
    expect(fired, isEmpty);

    // 来了新的：只弹这一条。
    client.next = NotificationFeed(items: [_n(1), _n(2), _n(3)]);
    await sync.poll();
    expect(fired, [
      [3]
    ]);
    expect(await store.load(), {1, 2, 3});
    await sync.stop();
  });

  test('拉取失败不影响调用方，下次还能接着拉', () async {
    final client = _FailingClient();
    final sync = NotificationSync(
      client: client,
      seenStore: MemorySeenStore(),
      onNew: (_) => fail('不该回调'),
    );
    await sync.poll();
    await sync.stop();
  });
}

class _FailingClient extends DeckClient {
  _FailingClient()
      : super(
            baseUrl: 'https://nc.example.com',
            username: 'ianzhi',
            appPassword: 'x');

  @override
  Future<PushEndpoints?> fetchPushEndpoints() async => null;

  @override
  Future<NotificationFeed> fetchNotifications({String? etag}) async =>
      throw DeckException('boom');
}
