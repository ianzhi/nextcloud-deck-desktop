// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/comment_threads.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

DeckComment c(
  int id, {
  int parentId = 0,
  DateTime? at,
  String actor = 'bob',
  bool pending = false,
}) =>
    DeckComment(
      id: id,
      cardId: 9,
      message: '评论 $id',
      actorId: actor,
      actorDisplayName: actor,
      parentId: parentId,
      createdAt: at,
      pending: pending,
    );

void main() {
  test('第 1 页与更早几页合并后按时间从早到晚排', () {
    final first = [
      c(3, at: DateTime(2026, 12, 3)),
      c(2, at: DateTime(2026, 12, 2)),
    ];
    final older = [c(1, at: DateTime(2026, 12, 1))];
    final merged = mergeCommentPages(first, older);
    expect(merged.map((e) => e.id), [1, 2, 3]);
  });

  test('同一 id 只留一份，以第 1 页那份为准', () {
    final first = [c(2, at: DateTime(2026, 12, 2), actor: 'alice')];
    final older = [
      c(2, at: DateTime(2026, 12, 2), actor: 'bob'),
      c(1, at: DateTime(2026, 12, 1)),
    ];
    final merged = mergeCommentPages(first, older);
    expect(merged.length, 2);
    expect(merged.last.actorId, 'alice');
  });

  test('没带时间的按最早处理，不会顶到最新', () {
    final merged = mergeCommentPages(
      [c(5, at: DateTime(2026, 12, 5))],
      [c(4)],
    );
    expect(merged.first.id, 4);
    expect(merged.last.id, 5);
  });

  test('父评论还没翻到的回复先当顶级显示，不会凭空消失', () {
    final threads = groupComments([
      c(10, at: DateTime(2026, 12, 1)),
      c(11, parentId: 999, at: DateTime(2026, 12, 2)),
    ]);
    expect(threads.top.map((e) => e.id), [10, 11]);
    expect(threads.replies, isEmpty);
  });

  test('有父评论的回复挂在父评论下面，不进顶级', () {
    final threads = groupComments([
      c(10, at: DateTime(2026, 12, 1)),
      c(11, parentId: 10, at: DateTime(2026, 12, 2)),
    ]);
    expect(threads.top.map((e) => e.id), [10]);
    expect(threads.replies[10]!.map((e) => e.id), [11]);
  });
}
