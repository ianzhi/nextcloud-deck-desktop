// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckActivityAttachmentsApi on DeckClientBase {
  // ---------------------------------------------------------------- 活动

  /// 卡片附件列表。
  ///
  /// 必须走 **v1.1**：v1.0 的 `AttachmentApiController::getAll` 里有一句
  /// `array_filter(..., type === 'deck_file')`，从网盘分享挂上来的 `file`
  /// 附件会被全部过滤掉，看着就像没挂上。v1.1 只多了路由里的 board/stack 段，
  /// 服务端不校验它们与卡片的关系，但带上真实值总归更稳妥。
  Future<List<DeckAttachment>> fetchAttachments(
    int cardId, {
    int boardId = 0,
    int stackId = 0,
  }) async {
    final data = _unwrapOcs(
      await _get(
        '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments',
        v11: true,
      ),
    );
    // 软删除的附件还在列表里（`deletedAt` 有值），要不要显示交给界面决定：
    // 这里全量返回，调用方自己按 [DeckAttachment.isDeleted] 过滤。
    return DeckClientBase._asList(data)
        .map((e) => DeckAttachment.fromJson(DeckClientBase._asMap(e)))
        .toList();
  }

  /// 恢复一个被软删的附件。
  ///
  /// 上游文档把 restore 写在 v1.0 组（路径不带 `{type}`），v1.1 也照着同形状
  /// 收了一份。这里先试 v1.1（新服务端走这条），404/405 再回落 v1.0。
  Future<void> restoreAttachment({
    required int boardId,
    required int stackId,
    required int cardId,
    required int attachmentId,
    String type = 'deck_file',
  }) async {
    final base = '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments';
    try {
      await _put('$base/$type/$attachmentId/restore', v11: true, body: null);
    } on DeckException catch (e) {
      if (e.statusCode != 404 && e.statusCode != 405) rethrow;
      await _put('$base/$attachmentId/restore', body: null);
    }
  }

  /// 删附件。v1.1 的路径里带 `{type}`（`deck_file` / `file`），
  /// 删分享挂载的附件这一步其实就是「取消分享」，网盘原件不动。
  Future<void> deleteAttachment({
    required int boardId,
    required int stackId,
    required int cardId,
    required int attachmentId,
    String type = 'deck_file',
  }) {
    return _delete(
      '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments/'
      '$type/$attachmentId',
      v11: true,
    );
  }

  /// 取附件内容（预览 / 下载用）。
  ///
  /// 只能走 **v1.1** 的 `display`：它对 `file` 类型（网盘分享挂上来的）也能
  /// 直接吐字节；老的 `/cards/{id}/attachment/{id}` 对这类附件是 403。
  /// 系统浏览器没有应用密码，所以这里必须自己带认证把字节拉回来。
  Future<Uint8List> downloadAttachment({
    required int boardId,
    required int stackId,
    required int cardId,
    required int attachmentId,
    String type = 'deck_file',
  }) async {
    try {
      final res = await _dio.get<List<int>>(
        _url(
          '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments/'
          '$type/$attachmentId',
          v11: true,
        ),
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(res.data ?? const <int>[]);
    } on DioException catch (e) {
      if (DeckClientBase._isOffline(e)) {
        throw DeckException(DeckStrings.current.errorNeedsNetwork);
      }
      throw _mapError(e);
    }
  }

  /// 附件原地更新（只支持 `deck_file` 类型，网盘分享挂上来的改不了）。
  ///
  /// 走 **v1.1** 的 `PUT .../attachments/{id}`，body 传 `title` / `data`。
  /// 用来给「随手传的文件」补个说明，比删了重传省事。
  Future<DeckAttachment> updateAttachment({
    required int boardId,
    required int stackId,
    required int cardId,
    required int attachmentId,
    String? title,
    String? data,
  }) async {
    final res = await _put(
      '/boards/$boardId/stacks/$stackId/cards/$cardId/attachments/'
      '$attachmentId',
      body: {
        if (title != null) 'title': title,
        if (data != null) 'data': data,
      },
      v11: true,
    );
    final payload = _unwrapOcs(res);
    final map = DeckClientBase._asMap(
      payload is Map && payload['attachment'] is Map
          ? payload['attachment']
          : payload,
    );
    return DeckAttachment.fromJson(map);
  }
}
