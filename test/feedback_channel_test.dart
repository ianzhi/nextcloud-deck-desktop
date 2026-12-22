// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/feedback_channel.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// 反馈看板/列的挑选规则：不够聪明，但得可预测。
void main() {
  DeckBoard board(int id, String title, {bool archived = false}) =>
      DeckBoard(id: id, title: title, archived: archived);

  DeckStack stack(int id, String title) =>
      DeckStack(id: id, title: title, boardId: 1, order: id);

  test('按名字认反馈看板，归档的不算', () {
    final boards = [
      board(9, '亚马逊运营'),
      board(4, '反馈与建议'),
      board(2, 'Feedback', archived: true),
      board(7, ' 反馈与建议 '),
    ];
    expect(pickFeedbackBoard(boards)?.id, 4);
  });

  test('没有符合名字的看板就返回 null，由调用方新建', () {
    expect(pickFeedbackBoard([board(1, '工作')]), isNull);
    expect(pickFeedbackBoard(const []), isNull);
  });

  test('列优先认收件箱/Inbox，认不出来退回第一列', () {
    expect(
      pickFeedbackStack(
        DeckBoard(id: 1, title: 'Feedback', stacks: [
          stack(1, 'Done'),
          stack(2, 'Inbox'),
          stack(3, '收件箱'),
        ]),
      )?.title,
      '收件箱',
    );
    expect(
      pickFeedbackStack(
        DeckBoard(id: 1, title: 'Feedback', stacks: [stack(1, 'A'), stack(2, 'B')]),
      )?.title,
      'A',
    );
    expect(pickFeedbackStack(const DeckBoard(id: 1, title: 'X')), isNull);
  });
}
