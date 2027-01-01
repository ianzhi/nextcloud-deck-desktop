// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/palette_query.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/card_filters.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';
import 'package:flutter_nc_deck/src/state/saved_views.dart';

part 'actions/base_actions.dart';
part 'actions/board_actions.dart';
part 'actions/stack_actions.dart';
part 'actions/card_actions.dart';
part 'actions/comment_actions.dart';
part 'actions/attachment_actions.dart';
part 'actions/conflict_actions.dart';
part 'actions/palette_actions.dart';

/// 所有写操作的门面：本地先落盘 + 入离线队列 + 立刻尝试推送。
///
/// 方法按领域摊到 `actions/` 下的几个 mixin 里（看板 / 列 / 卡片 / 评论 /
/// 附件 / 冲突），共用 `ActionsBase` 里的 `_apply`、`_remote` 两个骨架。
/// 拆的是文件和方法归属，不是行为——调用点全部不用改。
class DeckActions with
    ActionsBase,
    ConflictActions,
    PaletteActions,
    BoardActions,
    StackActions,
    CardActions,
    CommentActions,
    AttachmentActions {
  DeckActions(this._ref);

  @override
  final Ref _ref;

}

DeckBoard _withStacks(DeckBoard board, List<DeckStack> stacks) => DeckBoard(
      id: board.id,
      title: board.title,
      color: board.color,
      archived: board.archived,
      labels: board.labels,
      stacks: stacks,
    );

DeckBoard _replaceStack(
  DeckBoard board,
  int stackId,
  DeckStack Function(DeckStack stack) fn,
) =>
    _withStacks(board, [
      for (final stack in board.stacks)
        if (stack.id == stackId) fn(stack) else stack,
    ]);

/// [fn] 返回 null 表示把这张卡片从列里去掉。
DeckBoard _replaceCard(
  DeckBoard board,
  int stackId,
  int cardId,
  DeckCard? Function(DeckCard card) fn,
) =>
    _replaceStack(board, stackId, (stack) {
      final cards = <DeckCard>[];
      for (final card in stack.cards) {
        if (card.id == cardId) {
          final next = fn(card);
          if (next != null) cards.add(next);
        } else {
          cards.add(card);
        }
      }
      return stack.copyWith(cards: cards);
    });
