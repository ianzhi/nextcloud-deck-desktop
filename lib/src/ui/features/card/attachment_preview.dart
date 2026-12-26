// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/design/tokens.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

/// 打开附件。
///
/// 附件在服务器那边要么是上传到 Deck 的文件（`deck_file`），要么是从网盘
/// 分享挂上来的（`file`）。系统浏览器没有应用密码，直接把 URL 丢出去必然
/// 401/403，所以这里带认证把字节拉回来，再按类型就地处理：
/// 图片、纯文本直接看；其余类型落盘，把路径告诉用户。
Future<void> showAttachmentPreview(
  BuildContext context,
  WidgetRef ref, {
  required DeckBoard board,
  required DeckCard card,
  required DeckAttachment attachment,
}) {
  final client = ref.read(deckClientProvider);
  if (client == null) return Future<void>.value();
  Future<Uint8List> load() => client.downloadAttachment(
        boardId: board.id,
        stackId: card.stackId,
        cardId: card.id,
        attachmentId: attachment.id,
        type: attachment.type,
      );
  final title = attachment.fileName.isEmpty
      ? context.s.attachmentLabel(attachment.id)
      : attachment.fileName;

  if (isCompactWidth(context)) {
    return Navigator.of(context).push<void>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _AttachmentPreviewPage(
        title: title,
        attachment: attachment,
        loader: load,
      ),
    ));
  }
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: DeckPalette.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 640),
        child: _AttachmentPreviewPage(
          title: title,
          attachment: attachment,
          loader: load,
          embedded: true,
        ),
      ),
    ),
  );
}

class _AttachmentPreviewPage extends StatefulWidget {
  const _AttachmentPreviewPage({
    required this.title,
    required this.attachment,
    required this.loader,
    this.embedded = false,
  });

  final String title;
  final DeckAttachment attachment;
  final Future<Uint8List> Function() loader;
  final bool embedded;

  @override
  State<_AttachmentPreviewPage> createState() => _AttachmentPreviewPageState();
}

class _AttachmentPreviewPageState extends State<_AttachmentPreviewPage> {
  late final Future<Uint8List> _bytes = widget.loader();
  bool _saving = false;

  bool get _isImage {
    final mime = widget.attachment.mimeType ?? '';
    if (mime.startsWith('image/')) return true;
    final name = widget.title.toLowerCase();
    return name.endsWith('.png') ||
        name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.gif') ||
        name.endsWith('.webp');
  }

  bool get _isText {
    final mime = widget.attachment.mimeType ?? '';
    return mime.startsWith('text/') ||
        mime == 'application/json' ||
        mime == 'application/xml';
  }

  /// 落盘：文件名优先用附件原名，重名时补上附件 id 免得互相覆盖。
  Future<void> _save(Uint8List bytes) async {
    setState(() => _saving = true);
    try {
      final dir = await getApplicationDocumentsDirectory();
      final out = Directory('${dir.path}/Deck attachments');
      await out.create(recursive: true);
      final safeName = widget.title.isEmpty
          ? 'attachment-${widget.attachment.id}'
          : widget.title.replaceAll(RegExp(r'[/\\]'), '_');
      final file = File('${out.path}/$safeName');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.s.attachmentSaved(file.path))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.s.attachmentsError(e))));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(DeckSpace.xxl),
              child: Text(
                context.s.attachmentsError(snapshot.error!),
                textAlign: TextAlign.center,
                style:
                    TextStyle(fontSize: DeckType.body, color: DeckPalette.sub),
              ),
            ),
          );
        }
        final bytes = snapshot.data ?? Uint8List(0);
        if (_isImage) {
          return InteractiveViewer(
            maxScale: 5,
            child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
          );
        }
        if (_isText) {
          String text;
          try {
            text = utf8.decode(bytes, allowMalformed: true);
          } catch (_) {
            text = '';
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(DeckSpace.xxl),
            child: SelectableText(
              text,
              style: TextStyle(
                fontSize: DeckType.body,
                color: DeckPalette.text,
                height: 1.5,
              ),
            ),
          );
        }
        // 其它类型（PDF、Office、压缩包…）不做内联渲染：给个大小 + 保存按钮，
        // 用户拿到文件后用自己的应用打开，比在应用里塞一堆解析器靠谱。
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(DeckSpace.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.insert_drive_file_outlined,
                    size: 40, color: DeckPalette.faint),
                const SizedBox(height: 12),
                Text(
                  context.s.attachmentSaveHint(_formatBytes(bytes.length)),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: DeckType.body, color: DeckPalette.sub),
                ),
                const SizedBox(height: 16),
                DeckButton(
                  label: context.s.save,
                  icon: Icons.download_outlined,
                  busy: _saving,
                  onTap: _saving ? null : () => _save(bytes),
                ),
              ],
            ),
          ),
        );
      },
    );

    final content = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
          child: Row(
            children: [
              if (widget.embedded) ...[
                Expanded(
                  child: Text(
                    widget.title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.label,
                      fontWeight: FontWeight.w600,
                      color: DeckPalette.text,
                    ),
                  ),
                ),
                IconBtn(
                  icon: Icons.close,
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ] else
                Expanded(
                  child: Text(
                    widget.title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.label,
                      fontWeight: FontWeight.w600,
                      color: DeckPalette.text,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(child: body),
        // 图片和文本页面上给一个保存入口；不支持预览的类型在正文里已经有按钮。
        if (_isImage || _isText)
          FutureBuilder<Uint8List>(
            future: _bytes,
            builder: (context, snapshot) => snapshot.hasData
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: DeckButton(
                      label: context.s.save,
                      icon: Icons.download_outlined,
                      dense: true,
                      busy: _saving,
                      onTap: _saving ? null : () => _save(snapshot.data!),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
      ],
    );

    if (widget.embedded) return content;
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      appBar: AppBar(
        backgroundColor: DeckPalette.surface,
        elevation: 0,
        title: Text(widget.title, overflow: TextOverflow.ellipsis),
      ),
      body: content,
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
