// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../card_detail.dart';

/// 附件页：列表 + 上传 + 打开 + 删除。
class _AttachmentsSection extends ConsumerWidget {
  const _AttachmentsSection({required this.board, required this.card});

  final DeckBoard board;
  final DeckCard card;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final client = ref.read(deckClientProvider);
    if (client == null) return;
    await launchUrl(
      Uri.parse(client.cardWebUrl(board.id, card.id)),
      mode: LaunchMode.externalApplication,
    );
  }

  /// 统一的上传入口：先问「本机还是网盘」，再走对应分支。
  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final source = await showAttachmentSourcePicker(context);
    if (source == null || !context.mounted) return;
    switch (source) {
      case AttachmentSource.device:
        await _upload(context, ref);
      case AttachmentSource.cloud:
        await _shareFromFiles(context, ref);
    }
  }

  /// 从本机挑文件直接传给 Deck（multipart 到 OCS 的附件接口）。
  Future<void> _upload(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.platform.pickFiles(withData: true);
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    final bytes = file.bytes;
    // 桌面端 withData 会把内容读进内存；读不到就当用户取消，不折腾临时文件。
    if (bytes == null) return;
    await ref.read(deckActionsProvider).uploadAttachment(
          board,
          card,
          fileName: file.name,
          bytes: bytes,
        );
  }

  /// 从网盘（Nextcloud Files）挑一个已有文件，挂成卡片附件（不复制）。
  Future<void> _shareFromFiles(BuildContext context, WidgetRef ref) async {
    final entry = await showNextcloudFilePicker(context, ref);
    if (entry == null) return;
    await ref.read(deckActionsProvider).attachFileFromFiles(
          board,
          card,
          fileName: entry.name,
          path: entry.path,
        );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    DeckAttachment attachment,
  ) async {
    final ok = await confirm(
      context,
      title: context.s.removeAttachmentTitle(attachment.fileName),
      detail: context.s.removeAttachmentDetail,
      danger: true,
    );
    if (!ok) return;
    await ref
        .read(deckActionsProvider)
        .deleteAttachment(board, card, attachment);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(attachmentsProvider(card.id));
    final all = async.valueOrNull ?? const <DeckAttachment>[];
    final showDeleted = ref.watch(attachmentShowDeletedProvider(card.id));
    // 软删的附件默认藏起来，需要恢复时才展开看。
    final items = all.where((a) => showDeleted || !a.isDeleted).toList();
    final deletedCount = all.where((a) => a.isDeleted).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, DeckSpace.lg, DeckSpace.xxl, DeckSpace.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                context.s.tabAttachments(items.length),
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.faint),
              ),
              const Spacer(),
              IconBtn(
                icon: Icons.add,
                tooltip: context.s.addAttachmentTitle,
                size: 16,
                onTap: () => _add(context, ref),
              ),
              const SizedBox(width: 2),
              if (deletedCount > 0)
                IconBtn(
                  icon: showDeleted
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  tooltip: showDeleted
                      ? context.s.attachmentHideDeleted
                      : context.s.attachmentShowDeleted,
                  size: 13,
                  onTap: () => ref
                      .read(attachmentShowDeletedProvider(card.id).notifier)
                      .state = !showDeleted,
                ),
              IconBtn(
                icon: Icons.refresh,
                tooltip: context.s.refresh,
                size: 13,
                onTap: () => ref.invalidate(attachmentsProvider(card.id)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (async.isLoading && items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(context.s.loading,
                  style: TextStyle(
                      fontSize: DeckType.caption, color: DeckPalette.faint)),
            )
          else if (async.hasError)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DeckPalette.surfaceHi,
                borderRadius: DeckRadius.smAll,
              ),
              child: Text(
                context.s.attachmentsError(async.error ?? ''),
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.sub),
              ),
            )
          else if (items.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DeckPalette.surfaceHi,
                borderRadius: DeckRadius.smAll,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.s.attachmentsEmpty,
                    style: TextStyle(
                        fontSize: DeckType.body, color: DeckPalette.sub),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: DeckButton(
                      label: context.s.addAttachmentTitle,
                      kind: DeckButtonKind.ghost,
                      dense: true,
                      onTap: () => _add(context, ref),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final attachment in items)
              // 整行可点：图片、文本就地预览，其它类型落盘后提示路径。
              // 附件要带认证去取字节，系统浏览器拿不到，只能应用自己拉。
              InkWell(
                mouseCursor: DeckCursor.click,
                borderRadius: DeckRadius.smAll,
                // 已删除的附件取不到内容，别让人点了报错。
                onTap: attachment.isDeleted
                    ? null
                    : () => showAttachmentPreview(
                          context,
                          ref,
                          board: board,
                          card: card,
                          attachment: attachment,
                        ),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.fromLTRB(9, 7, 4, 7),
                  decoration: BoxDecoration(
                    color: DeckPalette.surfaceHi.withValues(alpha: 0.7),
                    borderRadius: DeckRadius.smAll,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        attachment.isImage
                            ? Icons.image_outlined
                            : Icons.insert_drive_file_outlined,
                        size: 15,
                        color: DeckPalette.sub,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    attachment.fileName.isEmpty
                                        ? context.s
                                            .attachmentLabel(attachment.id)
                                        : attachment.fileName,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: DeckType.body,
                                        color: attachment.isDeleted
                                            ? DeckPalette.faint
                                            : DeckPalette.text),
                                  ),
                                ),
                                if (attachment.isDeleted) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: DeckPalette.warn
                                          .withValues(alpha: 0.16),
                                      borderRadius: DeckRadius.xsAll,
                                    ),
                                    child: Text(
                                      context.s.attachmentDeletedTag,
                                      style: TextStyle(
                                          fontSize: DeckType.micro,
                                          color: DeckPalette.warn),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (attachment.path != null ||
                                attachment.size != null)
                              Text(
                                [
                                  if (attachment.path != null) attachment.path!,
                                  if (attachment.size != null)
                                    _formatSize(attachment.size!),
                                ].join(' · '),
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: DeckType.micro,
                                    color: DeckPalette.faint),
                              ),
                          ],
                        ),
                      ),
                      if (attachment.isDeleted)
                        IconBtn(
                          icon: Icons.restore,
                          tooltip: context.s.restoreAttachment,
                          size: 14,
                          onTap: () => ref
                              .read(deckActionsProvider)
                              .restoreAttachment(board, card, attachment),
                        )
                      else
                        IconBtn(
                          icon: Icons.open_in_new,
                          tooltip: context.s.openInWeb,
                          size: 14,
                          onTap: () => _open(context, ref),
                        ),
                      IconBtn(
                        icon: Icons.close,
                        tooltip: context.s.removeAttachment,
                        size: 14,
                        onTap: () => _delete(context, ref, attachment),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

String _formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}
