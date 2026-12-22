// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/server_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

/// 服务端通知的解析与挑选：这些逻辑决定了"弹不弹、跳哪儿"。
void main() {
  ServerNotification sample({
    int id = 1,
    String app = 'deck',
    String subject = '卡片已到期',
    String message = '',
    String? link,
  }) =>
      ServerNotification(
        id: id,
        app: app,
        datetime: DateTime(2026, 12, 22),
        subject: subject,
        message: message,
        link: link,
      );

  test('解析 OCS 的通知字段，时间转本地', () {
    final n = ServerNotification.fromJson({
      'notification_id': 60,
      'app': 'deck',
      'datetime': '2026-12-21T09:00:00+00:00',
      'object_type': 'card',
      'object_id': '30',
      'subject': '卡片已到期',
      'message': '',
      'link': 'https://nc.example.com/index.php/apps/deck/board/2/card/30',
    });
    expect(n.id, 60);
    expect(n.app, 'deck');
    expect(n.objectType, 'card');
    expect(n.datetime.isUtc, isFalse);
    expect(n.datetime.toUtc().hour, 9);
    expect(n.link, contains('/card/30'));
  });

  test('从链接里认出看板和卡片，别的链接一律不认', () {
    expect(
      cardLinkTarget(
          'https://nc.example.com/index.php/apps/deck/board/2/card/30'),
      (2, 30),
    );
    // 带语言前缀、带 query 也能认。
    expect(
      cardLinkTarget(
          'https://nc.example.com/zh-Hans/index.php/apps/deck/board/12/card/7?x=1'),
      (12, 7),
    );
    expect(cardLinkTarget('https://nc.example.com/index.php/apps/deck/board/2'),
        isNull);
    expect(cardLinkTarget(null), isNull);
    expect(cardLinkTarget(''), isNull);
  });

  test('只挑没见过的，按 id 升序', () {
    final items = [sample(id: 5), sample(id: 2), sample(id: 9)];
    final fresh = unseenNotifications(items, {9});
    expect(fresh.map((n) => n.id).toList(), [2, 5]);
    expect(unseenNotifications(items, {2, 5, 9}), isEmpty);
  });

  test('标题用服务端文案，空掉就退回应用名；正文同理', () {
    expect(notificationTitleOf(sample(subject: '  卡片已到期 ')), '卡片已到期');
    expect(notificationTitleOf(sample(subject: '')), 'deck');
    expect(notificationBodyOf(sample(message: '补充说明')), '补充说明');
    expect(notificationBodyOf(sample()), 'deck');
  });
}
