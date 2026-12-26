// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/notification_inbox.dart';
import 'package:flutter_nc_deck/src/core/server_notifications.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/notification_inbox_state.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/pages/notifications_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

ServerNotification _note(
  int id, {
  String subject = '一张卡片到期了',
  String? link,
  DateTime? at,
}) {
  return ServerNotification(
    id: id,
    app: 'deck',
    datetime: at ?? DateTime(2026, 12, 22, 9, 30),
    subject: subject,
    message: '',
    link: link,
  );
}

void main() {
  group('合并与去重', () {
    test('新通知插到最前，同 id 以新内容为准', () {
      final merged = mergeInbox(
        [InboxEntry(note: _note(1, subject: '旧文案'), read: true)],
        [_note(2), _note(1, subject: '新文案')],
      );

      expect(merged.map((e) => e.id), [2, 1]);
      expect(merged.last.note.subject, '新文案');
      // 读过就一直是读过：服务器重复推同一批不该重新冒红点。
      expect(merged.last.read, isTrue);
      expect(merged.first.read, isFalse);
    });

    test('首次同步整批算已读', () {
      final merged = mergeInbox(const [], [_note(1), _note(2)], markRead: true);
      expect(merged.every((e) => e.read), isTrue);
      expect(unreadCount(merged), 0);
    });

    test('超过上限砍掉最旧的', () {
      final many = [for (var i = 1; i <= inboxLimit + 5; i++) _note(i)];
      final merged = mergeInbox(const [], many);
      expect(merged.length, inboxLimit);
      expect(merged.first.id, inboxLimit + 5);
      expect(merged.last.id, 6);
    });

    test('删除只去掉那一条', () {
      final entries = [
        InboxEntry(note: _note(2), read: false),
        InboxEntry(note: _note(1), read: true),
      ];
      final left = withoutEntry(entries, 2);
      expect(left.map((e) => e.id), [1]);
    });
  });

  group('落盘', () {
    test('编码再解码：顺序、已读、链接都还在', () {
      final entries = [
        InboxEntry(
          note: _note(7, link: 'https://pan.example/apps/deck/board/2/card/101'),
          read: false,
        ),
        InboxEntry(note: _note(6), read: true),
      ];
      final decoded = decodeInbox(encodeInbox(entries));
      expect(decoded.map((e) => e.id), [7, 6]);
      expect(decoded.first.read, isFalse);
      expect(decoded.last.read, isTrue);
      // 链接要能反解出卡片目标，不然点进去不知道去哪。
      expect(cardLinkTarget(decoded.first.note.link), (2, 101));
    });

    test('坏数据当空列表，不炸', () {
      expect(decodeInbox('not json'), isEmpty);
      expect(decodeInbox('[{"id":0}]'), isEmpty);
      expect(decodeInbox(null), isEmpty);
    });
  });

  group('按天分组', () {
    test('今天的归一组，昨天的归一组，组内保持传入顺序', () {
      final now = DateTime(2026, 12, 22, 12);
      final groups = groupByDay([
        InboxEntry(note: _note(4, at: DateTime(2026, 12, 22, 11)), read: false),
        InboxEntry(note: _note(3, at: DateTime(2026, 12, 22, 9)), read: false),
        InboxEntry(note: _note(2, at: DateTime(2026, 12, 21, 20)), read: false),
      ], now: now);

      expect(groups.length, 2);
      expect(groups.first.entries.map((e) => e.id), [4, 3]);
      expect(groups.last.entries.map((e) => e.id), [2]);
      expect(groups.last.day, DateTime(2026, 12, 21));
    });
  });

  group('界面', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<ProviderContainer> pumpInbox(
      WidgetTester tester,
      List<InboxEntry> entries,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      // 直接塞状态：这一页只关心怎么显示和交互，落盘在上面单独测了。
      container.read(notificationInboxProvider.notifier).state =
          NotificationInboxState(entries: entries, loading: false);

      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: DeckStringsScope(
          strings: DeckStrings.forLocale(const Locale('zh')),
          child: MaterialApp(
            theme: ThemeData(platform: TargetPlatform.android),
            home: const Scaffold(body: NotificationsView()),
          ),
        ),
      ));
      await tester.pump();
      return container;
    }

    testWidgets('列出标题与时间，未读的加粗并可全部已读', (tester) async {
      final container = await pumpInbox(tester, [
        InboxEntry(note: _note(9, subject: '有人评论了你的卡片'), read: false),
        InboxEntry(note: _note(8, subject: '卡片明天到期'), read: true),
      ]);

      expect(find.text('有人评论了你的卡片'), findsOneWidget);
      expect(find.text('卡片明天到期'), findsOneWidget);
      expect(container.read(notificationUnreadProvider), 1);

      await tester.tap(find.byTooltip('全部已读'));
      await tester.pump();

      expect(container.read(notificationUnreadProvider), 0);
    });

    testWidgets('空列表给说明', (tester) async {
      await pumpInbox(tester, const []);
      expect(find.text('还没有通知'), findsOneWidget);
    });

    testWidgets('点一条会标记已读并带出跳转目标', (tester) async {
      final container = await pumpInbox(tester, [
        InboxEntry(
          note: _note(
            5,
            subject: '被指派了一张卡',
            link: 'https://pan.example/apps/deck/board/2/card/101',
          ),
          read: false,
        ),
      ]);

      await tester.tap(find.text('被指派了一张卡'));
      await tester.pump();
      await tester.pump();

      expect(container.read(notificationInboxProvider).entries.first.read,
          isTrue);
      final target = container.read(notificationTapProvider);
      expect(target?.boardId, 2);
      expect(target?.cardId, 101);
    });
  });
}
