// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';

/// 一张「有我没读的评论」的卡。
class UnreadCommentHit {
  const UnreadCommentHit({
    required this.board,
    required this.card,
    required this.count,
  });

  final DeckBoard board;
  final DeckCard card;

  /// 这张卡上我没读的评论条数（服务端算的 `commentsUnread`）。
  final int count;
}

/// 从各看板里挑出「有未读评论」的卡：归档的看板、归档的列、归档的卡都不算，
/// 那些平时根本看不见，列出来只会让人找不到。
///
/// 顺序按未读条数从多到少，条数一样时按看板标题、卡片标题排，
/// 保证同样的数据每次显示顺序一致。
List<UnreadCommentHit> collectUnreadComments(Iterable<DeckBoard> boards) {
  final hits = <UnreadCommentHit>[];
  for (final board in boards) {
    if (board.archived) continue;
    for (final stack in board.stacks) {
      if (stack.archived) continue;
      for (final card in stack.cards) {
        if (card.archived || card.commentsUnread <= 0) continue;
        hits.add(UnreadCommentHit(
          board: board,
          card: card,
          count: card.commentsUnread,
        ));
      }
    }
  }
  hits.sort((a, b) {
    final byCount = b.count.compareTo(a.count);
    if (byCount != 0) return byCount;
    final byBoard = a.board.title.compareTo(b.board.title);
    if (byBoard != 0) return byBoard;
    return a.card.title.compareTo(b.card.title);
  });
  return hits;
}

/// 未读评论总数。
int totalUnreadComments(Iterable<UnreadCommentHit> hits) =>
    hits.fold(0, (sum, hit) => sum + hit.count);
