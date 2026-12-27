// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_actions.dart';

mixin CommentActions on ActionsBase {
  Future<bool> addComment(int cardId, String message,
      {int parentId = 0}) async {
    final store = _store;
    if (store == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    if (message.runes.length > deckCommentMaxLength) {
      _banner(DeckStrings.current.errorCommentTooLong(deckCommentMaxLength));
      return false;
    }
    final account = _ref.read(activeAccountProvider);
    final localId = -DateTime.now().microsecondsSinceEpoch;
    final local = DeckComment(
      id: localId,
      cardId: cardId,
      message: message,
      actorId: account?.username ?? '',
      actorDisplayName: account?.label ?? DeckStrings.current.me,
      parentId: parentId,
      createdAt: DateTime.now(),
      pending: true,
    );
    final cached = await store.readComments(cardId);
    await store.writeComments(cardId, [...?cached?.comments, local]);

    final pending = await store.enqueue(PendingOp(
      method: 'POST',
      path: '/cards/$cardId/comments',
      body: {
        'message': message,
        if (parentId != 0) 'parentId': parentId,
      },
      createdAt: DateTime.now(),
      localId: localId,
      ocs: true,
    ));
    final sync = _ref.read(syncControllerProvider.notifier);
    await sync.setPending(pending);
    _ref.invalidate(commentsProvider(cardId));

    if (!_ref.read(syncControllerProvider).offline) {
      await sync.flush();
      _ref.invalidate(commentsProvider(cardId));
    }
    if (_ref.read(syncControllerProvider).offline) {
      _banner(DeckStrings.current.errorCommentQueued);
    }
    return true;
  }

  /// 改评论。只在线上做：改的是服务器上已有的那条，离线排队重放容易盖掉
  /// 别人后来写的内容，失败就直接提示。
  /// 改完返回服务端那条（UI 用它替换列表里的旧内容）；失败返回 null。
  Future<DeckComment?> editComment(
      int cardId, DeckComment comment, String message) async {
    final client = _ref.read(deckClientProvider);
    final store = _store;
    if (client == null || store == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return null;
    }
    final text = message.trim();
    if (text.isEmpty) return null;
    if (text == comment.message) return comment;
    if (text.runes.length > deckCommentMaxLength) {
      _banner(DeckStrings.current.errorCommentTooLong(deckCommentMaxLength));
      return null;
    }
    try {
      final updated = await client.updateComment(cardId, comment.id, text);
      final cached = await store.readComments(cardId);
      if (cached != null) {
        await store.writeComments(
          cardId,
          cached.comments.map((c) => c.id == updated.id ? updated : c).toList(),
        );
      }
      _ref.read(syncControllerProvider.notifier).markOnline();
      _ref.invalidate(commentsProvider(cardId));
      return updated;
    } on DeckException catch (e) {
      _banner(e.message);
      return null;
    }
  }


  Future<bool> deleteComment(int cardId, DeckComment comment) async {
    final store = _store;
    if (store == null) return false;

    Future<void> dropFromCache() async {
      final cached = await store.readComments(cardId);
      if (cached == null) return;
      await store.writeComments(
        cardId,
        cached.comments.where((c) => c.id != comment.id).toList(),
      );
    }

    if (comment.id < 0) {
      // 还没发出去的评论：撤掉那条 POST 就行。
      await store.dropQueuedCreate(comment.id);
      await dropFromCache();
      await _ref.read(syncControllerProvider.notifier).reload();
      _ref.invalidate(commentsProvider(cardId));
      return true;
    }

    await dropFromCache();
    final pending = await store.enqueue(PendingOp(
      method: 'DELETE',
      path: '/cards/$cardId/comments/${comment.id}',
      createdAt: DateTime.now(),
      ocs: true,
    ));
    final sync = _ref.read(syncControllerProvider.notifier);
    await sync.setPending(pending);
    _ref.invalidate(commentsProvider(cardId));
    if (!_ref.read(syncControllerProvider).offline) {
      await sync.flush();
      _ref.invalidate(commentsProvider(cardId));
    }
    return true;
  }

  // --- 内部 ---
}
