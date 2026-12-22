// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_reminders.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

DeckCard _card({
  required int id,
  DateTime? due,
  DateTime? done,
  bool archived = false,
}) =>
    DeckCard(
      id: id,
      stackId: 1,
      title: '卡片 $id',
      description: '',
      type: 'plain',
      order: id,
      lastModified: 0,
      archived: archived,
      dueDate: due,
      done: done,
    );

DeckBoard _board(List<DeckCard> cards, {bool archived = false}) => DeckBoard(
      id: 1,
      title: '亚马逊运营',
      stacks: [
        DeckStack(
          id: 1,
          title: '待办',
          boardId: 1,
          order: 0,
          archived: archived,
          cards: cards,
        ),
      ],
    );

void main() {
  final now = DateTime(2026, 12, 21, 10);

  test('只收未完成、在时间窗内的卡片', () {
    final reminders = collectDueReminders(
      [
        _board([
          // 只有日期：挪到当天 9:00，已经过去就不再提醒。
          _card(id: 1, due: DateTime(2026, 12, 20)),
          _card(id: 2, due: DateTime(2026, 12, 25)),
          // 具体时间：按原时刻。
          _card(id: 3, due: DateTime(2026, 12, 22, 18, 30)),
          // 已完成 / 已归档的卡片不提醒。
          _card(id: 4, due: DateTime(2026, 12, 23), done: DateTime(2026, 12, 21)),
          _card(id: 5, due: DateTime(2026, 12, 23), archived: true),
          // 超出 30 天窗口。
          _card(id: 6, due: DateTime(2027, 3, 1)),
        ]),
      ],
      now: now,
      bodyOf: (board, stack) => '${board.title} · ${stack.title}',
    );

    expect(reminders.map((r) => r.id), [3, 2]);
    expect(reminders.first.at, DateTime(2026, 12, 22, 18, 30));
    expect(reminders.last.at, DateTime(2026, 12, 25, 9));
    expect(reminders.last.body, '亚马逊运营 · 待办');
  });

  test('归档列与回收站里的看板不出提醒', () {
    final reminders = collectDueReminders(
      [
        _board([_card(id: 1, due: DateTime(2026, 12, 25))], archived: true),
        DeckBoard(
          id: 2,
          title: '删掉的',
          deletedAt: DateTime(2026, 12, 20),
          stacks: [
            DeckStack(
              id: 2,
              title: '列',
              boardId: 2,
              order: 0,
              cards: [_card(id: 2, due: DateTime(2026, 12, 25))],
            ),
          ],
        ),
      ],
      now: now,
    );
    expect(reminders, isEmpty);
  });

  test('到期提醒开关能往返设置', () {
    const settings = DeckSettings();
    expect(settings.dueReminders, isTrue);
    expect(settings.copyWith(dueReminders: false).dueReminders, isFalse);

    final json = settings.copyWith(dueReminders: false).toJson();
    expect(json['dueReminders'], isFalse);
    expect(DeckSettings.fromJson(json).dueReminders, isFalse);
    // 老配置文件没有这个键，默认开。
    expect(DeckSettings.fromJson({'accounts': []}).dueReminders, isTrue);
  });

  test('通知带着卡片所属看板，点击能解出跳转目标', () {
    final reminders = collectDueReminders(
      [
        _board([
          _card(id: 7, due: now.add(const Duration(days: 2))),
        ]),
      ],
      now: now,
    );
    expect(reminders.single.boardId, 1);

    final target = NotificationTarget(boardId: 1, cardId: 7);
    final decoded = NotificationTarget.decode(target.encode());
    expect(decoded?.boardId, 1);
    expect(decoded?.cardId, 7);
    // 脏 payload（手工改造的、或旧版本留下的）一律当作没有目标。
    expect(NotificationTarget.decode(null), isNull);
    expect(NotificationTarget.decode(''), isNull);
    expect(NotificationTarget.decode('1'), isNull);
    expect(NotificationTarget.decode('a:b'), isNull);
  });
}
