// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 反馈的第二条通道：写进**当前这台服务器**的 Deck 看板。
///
/// 和 GitHub 那条路的分工：GitHub 是公开的、给所有用户提给开发者；
/// 这条是"私域的"——反馈落在反馈者自己的 Nextcloud 上，看得见的只有
/// 这台服务器上的人。适合自建/团队自用：老板和同事在网页端就能看到，
/// 不需要谁有 GitHub 账号，也不把内部信息推给第三方。
library;

import 'deck_client.dart';
import 'models.dart';

/// 反馈看板的名字。按语言各认一个，方便用户自己改动前后仍能匹配上。
const List<String> feedbackBoardTitles = [
  '反馈与建议',
  'Feedback',
  'Deck Desktop 反馈',
];

/// 反馈卡片落在哪一列：优先"收件箱 / Inbox"，没有就新建。
const List<String> feedbackStackTitles = ['收件箱', 'Inbox', '待处理'];

/// 在已有看板里挑反馈看板：不取归档的，同名里取 id 最小的（先建的那块）。
DeckBoard? pickFeedbackBoard(List<DeckBoard> boards) {
  DeckBoard? found;
  for (final board in boards) {
    if (board.archived) continue;
    if (!feedbackBoardTitles.contains(board.title.trim())) continue;
    if (found == null || board.id < found.id) found = board;
  }
  return found;
}

/// 在反馈看板里挑一列：先按名字认，认不出来就退回第一列。
DeckStack? pickFeedbackStack(DeckBoard board) {
  if (board.stacks.isEmpty) return null;
  for (final title in feedbackStackTitles) {
    for (final stack in board.stacks) {
      if (stack.title.trim() == title) return stack;
    }
  }
  return board.stacks.first;
}

/// 把一次反馈写成看板上的一张卡。
///
/// 看板不存在就建一块（带"收件箱"一列），存在但一列都没有就补一列。
/// 走的是普通 Deck 接口，所以权限、离线队列这些行为和手动建卡完全一致。
class DeckFeedbackChannel {
  DeckFeedbackChannel(this.client, {this.boardTitle, this.stackTitle});

  final DeckClient client;

  /// 建新看板/新列时用的名字；不传就用当前语言里的默认名。
  final String? boardTitle;
  final String? stackTitle;

  Future<DeckCard> submit({
    required String title,
    required String description,
  }) async {
    final boardName = boardTitle ?? feedbackBoardTitles.first;
    final stackName = stackTitle ?? feedbackStackTitles.first;

    final boards = await client.fetchBoards();
    final existing = pickFeedbackBoard(boards);

    // 列表接口不带 stacks，得单独拉一次详情才能知道列。
    final board = existing != null
        ? await client.fetchBoard(existing.id)
        : await client.fetchBoard((await client.createBoard(boardName)).id);

    var stack = pickFeedbackStack(board);
    if (stack == null) {
      stack = await client.createStack(boardId: board.id, title: stackName);
    }

    return client.createCard(
      boardId: board.id,
      stackId: stack.id,
      title: title,
      description: description,
    );
  }
}
