// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/my_day.dart';
import 'package:flutter_test/flutter_test.dart';

DeckCard card(
  int id, {
  DateTime? due,
  bool done = false,
  List<String> assigned = const [],
  int order = 0,
}) =>
    DeckCard(
      id: id,
      stackId: 11,
      title: 'C$id',
      description: '',
      type: 'plain',
      order: order,
      lastModified: 0,
      archived: false,
      done: done ? DateTime(2026, 1, 1) : null,
      dueDate: due,
      assignedUsers: assigned,
    );

DeckStack stack(List<DeckCard> cards, {bool archived = false}) => DeckStack(
      id: 11,
      title: 'Todo',
      boardId: 1,
      order: 0,
      cards: cards,
      archived: archived,
    );

DeckBoard board(
  int id,
  List<DeckStack> stacks, {
  bool archived = false,
}) =>
    DeckBoard(
      id: id,
      title: 'B$id',
      color: '0082c9',
      stacks: stacks,
      archived: archived,
    );

void main() {
  final now = DateTime(2026, 12, 22, 15, 30);

  test('逾期与今天分开，并按到期升序', () {
    final b = board(1, [
      stack([
        card(1, due: DateTime(2026, 12, 20)),
        card(2, due: DateTime(2026, 12, 22, 9)),
        card(3, due: DateTime(2026, 12, 18)),
      ]),
    ]);
    final myDay = collectMyDay([b], uid: 'ianzhi', now: now);
    expect(myDay.overdue.map((e) => e.card.id), [3, 1]);
    expect(myDay.today.map((e) => e.card.id), [2]);
    expect(myDay.assigned, isEmpty);
    expect(myDay.todayCount, 3);
  });

  test('只有指派给我的才进"指派给我"，别人的活不混进来', () {
    final b = board(1, [
      stack([
        card(1, assigned: ['ianzhi']),
        card(2, assigned: ['someone']),
        card(3, assigned: ['someone'], due: DateTime(2026, 12, 25)),
      ]),
    ]);
    final myDay = collectMyDay([b], uid: 'IanZhi', now: now);
    expect(myDay.assigned.map((e) => e.card.id), [1]);
    expect(myDay.total, 1);
  });

  test('没人指派但今天到期的算进来，别人指派的今天到期不算', () {
    final b = board(1, [
      stack([
        card(1, due: DateTime(2026, 12, 22)),
        card(2, due: DateTime(2026, 12, 22), assigned: ['someone']),
      ]),
    ]);
    final myDay = collectMyDay([b], uid: 'ianzhi', now: now);
    expect(myDay.today.map((e) => e.card.id), [1]);
  });

  test('已完成、归档看板、归档列都跳过', () {
    final boards = [
      board(1, [
        stack([card(1, done: true, due: DateTime(2026, 12, 20))]),
        stack([card(2, due: DateTime(2026, 12, 20))], archived: true),
      ]),
      board(2, [
        stack([card(3, due: DateTime(2026, 12, 20))]),
      ], archived: true),
    ];
    expect(collectMyDay(boards, uid: 'ianzhi', now: now).total, 0);
  });

  test('没登录（uid 为空）只剩"今天到期且没人指派"的那些', () {
    final b = board(1, [
      stack([
        card(1, due: DateTime(2026, 12, 20)),
        card(2, assigned: ['ianzhi']),
      ]),
    ]);
    final myDay = collectMyDay([b], uid: '', now: now);
    expect(myDay.overdue.map((e) => e.card.id), [1]);
    expect(myDay.assigned, isEmpty);
  });

  test('同一天到期按卡片 order 排', () {
    final due = DateTime(2026, 12, 21);
    final b = board(1, [
      stack([
        card(1, due: due, order: 3),
        card(2, due: due, order: 1),
        card(3, due: due, order: 2),
      ]),
    ]);
    expect(
      collectMyDay([b], uid: 'ianzhi', now: now)
          .overdue
          .map((e) => e.card.order),
      [1, 2, 3],
    );
  });
}
