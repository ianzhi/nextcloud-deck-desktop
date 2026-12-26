// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/notification_sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_nc_deck/src/state/server_notification_service.dart';

/// 服务器通知的开关与去重账本。
void main() {
  test('服务器通知开关默认开，能存能读，老配置也当开', () {
    expect(const DeckSettings().serverNotifications, isTrue);

    final off = const DeckSettings().copyWith(serverNotifications: false);
    final restored = DeckSettings.fromJson(off.toJson());
    expect(restored.serverNotifications, isFalse);

    // 旧版本存下来的配置里没有这个键：当成开，行为和之前一致。
    expect(DeckSettings.fromJson(const {}).serverNotifications, isTrue);
  });

  test('去重账本按账号分开存，能往返', () async {
    SharedPreferences.setMockInitialValues({});
    final store = PrefsSeenStore('notifications.seen.https://nc|ianzhi');
    await store.save({60, 55, 1});
    expect(await store.load(), {1, 55, 60});

    // 另一个账号看不到对方的记录。
    final other = PrefsSeenStore('notifications.seen.https://nc|bob');
    expect(await other.load(), isEmpty);

    // 脏数据不会把解析弄崩。
    SharedPreferences.setMockInitialValues({
      'notifications.seen.x': <String>['1', 'abc', '2'],
    });
    expect(await PrefsSeenStore('notifications.seen.x').load(), {1, 2});
  });

  test('内存账本行为一致（测试替身）', () async {
    final store = MemorySeenStore({3});
    expect(await store.load(), {3});
    await store.save({3, 4});
    expect(await store.load(), {3, 4});
  });
}
