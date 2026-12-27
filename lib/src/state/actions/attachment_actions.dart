// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_actions.dart';

mixin AttachmentActions on ActionsBase {
  /// 上传附件。附件不上离线队列：内容是二进制，队列只存 JSON，
  /// 断网时直接提示，别让用户以为传上去了。
  Future<bool> uploadAttachment(
    DeckBoard board,
    DeckCard card, {
    required String fileName,
    required List<int> bytes,
  }) async {
    final client = _client;
    if (client == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    if (card.id < 0) {
      _banner(DeckStrings.current.uploadNeedsSyncedCard);
      return false;
    }
    try {
      await client.uploadAttachment(
        boardId: board.id,
        stackId: card.stackId,
        cardId: card.id,
        fileName: fileName,
        bytes: bytes,
      );
    } on DeckOfflineException {
      _ref.read(syncControllerProvider.notifier).markOffline();
      _banner(DeckStrings.current.errorCommentRequiresNetwork);
      return false;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
    _ref.read(syncControllerProvider.notifier).markOnline();
    _ref.invalidate(attachmentsProvider(card.id));
    _banner(DeckStrings.current.uploadedAttachment(fileName));
    return true;
  }

  /// 把网盘里已有的文件挂到卡片上（官方网页端的「Share from Files」）。
  ///
  /// 不是上传：Deck 用 share_type=12 的分享表示「文件型附件」，所以原件
  /// 留在网盘原位，卡片里点开就是同一个文件。
  Future<bool> attachFileFromFiles(
    DeckBoard board,
    DeckCard card, {
    required String fileName,
    required String path,
  }) async {
    final client = _client;
    if (client == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    if (card.id < 0) {
      _banner(DeckStrings.current.uploadNeedsSyncedCard);
      return false;
    }
    try {
      await client.shareFileWithCard(cardId: card.id, path: path);
    } on DeckOfflineException {
      _ref.read(syncControllerProvider.notifier).markOffline();
      _banner(DeckStrings.current.errorNeedsNetwork);
      return false;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
    _ref.read(syncControllerProvider.notifier).markOnline();
    _ref.invalidate(attachmentsProvider(card.id));
    _banner(DeckStrings.current.sharedAttachment(fileName));
    return true;
  }

  Future<bool> deleteAttachment(
    DeckBoard board,
    DeckCard card,
    DeckAttachment attachment,
  ) async {
    final client = _client;
    final store = _store;
    if (client == null || store == null) return false;
    try {
      await client.deleteAttachment(
        boardId: board.id,
        stackId: card.stackId,
        cardId: card.id,
        attachmentId: attachment.id,
        type: attachment.type,
      );
    } on DeckOfflineException {
      _ref.read(syncControllerProvider.notifier).markOffline();
      _banner(DeckStrings.current.errorCommentRequiresNetwork);
      return false;
    } catch (e) {
      _banner(DeckStrings.current.errorDeleteAttachment(e));
      return false;
    }
    // 本地缓存里的卡片同步减掉这一条，别等下次整板刷新。
    final cached = await store.readBoard(board.id);
    if (cached != null) {
      await store.writeBoard(
        _replaceCard(cached.board, card.stackId, card.id, (c) {
          return c.copyWith(
            attachments:
                c.attachments.where((a) => a.id != attachment.id).toList(),
            attachmentCount: (c.attachmentCount - 1).clamp(0, 1 << 30),
          );
        }),
      );
    }
    _ref.invalidate(attachmentsProvider(card.id));
    _ref.invalidate(boardRemoteProvider);
    _ref.invalidate(boardsProvider);
    return true;
  }

  /// 恢复一个被软删的附件。只在线上做——附件在服务器上，本地改了也没用。
  Future<bool> restoreAttachment(
    DeckBoard board,
    DeckCard card,
    DeckAttachment attachment,
  ) async {
    final client = _client;
    if (client == null) {
      _banner(DeckStrings.current.errorNotLoggedIn);
      return false;
    }
    try {
      await client.restoreAttachment(
        boardId: board.id,
        stackId: card.stackId,
        cardId: card.id,
        attachmentId: attachment.id,
        type: attachment.type,
      );
    } on DeckOfflineException {
      _ref.read(syncControllerProvider.notifier).markOffline();
      _banner(DeckStrings.current.errorNeedsNetwork);
      return false;
    } on DeckException catch (e) {
      _banner(e.message);
      return false;
    }
    _ref.read(syncControllerProvider.notifier).markOnline();
    _ref.invalidate(attachmentsProvider(card.id));
    _ref.invalidate(boardRemoteProvider);
    return true;
  }
}
