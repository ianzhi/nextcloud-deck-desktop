// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/nextcloud_files.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 打开网盘（Nextcloud Files）选择器；选中文件返回它，取消返回 null。
///
/// 只负责「选」，真正的挂在卡片上在 `DeckActions.attachFileFromFiles`，
/// 这样选择器可测，上传错误也能走统一的提示条。
Future<NcEntry?> showNextcloudFilePicker(
  BuildContext context,
  WidgetRef ref,
) async {
  final files = ref.read(filesBrowserProvider);
  if (files == null) return null;
  return showDialog<NcEntry>(
    context: context,
    builder: (context) => _FilesPicker(files: files),
  );
}

class _FilesPicker extends StatefulWidget {
  const _FilesPicker({required this.files});

  final NextcloudFiles files;

  @override
  State<_FilesPicker> createState() => _FilesPickerState();
}

class _FilesPickerState extends State<_FilesPicker> {
  String _path = '';
  Future<List<NcEntry>>? _list;

  @override
  void initState() {
    super.initState();
    _open('');
  }

  void _open(String path) {
    // 换掉 future 就够了：FutureBuilder 只认最新那个，旧请求回来也画不上来。
    setState(() {
      _path = path;
      _list = widget.files.list(path);
    });
  }

  void _up() {
    final cut = _path.lastIndexOf('/');
    _open(cut <= 0 ? '' : _path.substring(0, cut));
  }

  @override
  Widget build(BuildContext context) {
    final crumbs = _path.isEmpty ? const <String>[] : _path.split('/');
    return Dialog(
      backgroundColor: DeckPalette.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
      shape: RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 520),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
              child: Row(
                children: [
                  if (_path.isNotEmpty)
                    IconBtn(
                      icon: Icons.arrow_upward,
                      tooltip: context.s.backToBoard,
                      size: 15,
                      onTap: _up,
                    ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      context.s.filesPickTitle,
                      style: TextStyle(
                        fontSize: DeckType.title,
                        fontWeight: FontWeight.w600,
                        color: DeckPalette.text,
                      ),
                    ),
                  ),
                  IconBtn(
                    icon: Icons.close,
                    tooltip: context.s.close,
                    size: 15,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _Crumb(
                      label: context.s.filesRoot,
                      onTap: () => _open(''),
                    ),
                    for (final (i, name) in crumbs.indexed) ...[
                      Icon(Icons.chevron_right,
                          size: 13, color: DeckPalette.faint),
                      _Crumb(
                        label: name,
                        onTap: i == crumbs.length - 1
                            ? null
                            : () => _open(crumbs.take(i + 1).join('/')),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const DeckHairline(),
            Expanded(child: _body(context)),
            const DeckHairline(),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              child: Text(
                context.s.filesShareHint,
                style: TextStyle(
                  fontSize: DeckType.micro,
                  color: DeckPalette.faint,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    return FutureBuilder<List<NcEntry>>(
      future: _list,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(DeckSpace.xxl),
              child: Text(
                context.s.loading,
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.faint),
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(DeckSpace.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${snapshot.error}',
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: DeckPalette.danger,
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => _open(_path),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 26),
                    padding: EdgeInsets.zero,
                    foregroundColor: DeckPalette.accent,
                    textStyle: const TextStyle(fontSize: DeckType.caption),
                  ),
                  child: Text(context.s.retry),
                ),
              ],
            ),
          );
        }
        final items = snapshot.data ?? const <NcEntry>[];
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(DeckSpace.xxl),
              child: Text(
                context.s.filesEmptyFolder,
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.faint),
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            return _EntryRow(
              entry: item,
              onTap: () {
                if (item.isFolder) {
                  _open(item.path);
                } else {
                  Navigator.of(context).pop(item);
                }
              },
            );
          },
        );
      },
    );
  }
}

class _Crumb extends StatelessWidget {
  const _Crumb({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      style: TextStyle(
        fontSize: DeckType.caption,
        color: onTap == null ? DeckPalette.sub : DeckPalette.accent,
      ),
    );
    if (onTap == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: text,
      );
    }
    return InkWell(
      mouseCursor: DeckCursor.click,
      onTap: onTap,
      borderRadius: DeckRadius.xsAll,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        child: text,
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry, required this.onTap});

  final NcEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      if (entry.size != null) _formatSize(entry.size!),
      if (entry.modifiedAt != null) _formatDate(entry.modifiedAt!),
    ].join(' · ');
    return InkWell(
      mouseCursor: DeckCursor.click,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
        child: Row(
          children: [
            Icon(
              entry.isFolder
                  ? Icons.folder_outlined
                  : Icons.insert_drive_file_outlined,
              size: 16,
              color: entry.isFolder ? DeckPalette.warn : DeckPalette.sub,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: DeckType.body, color: DeckPalette.text),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      style: TextStyle(
                          fontSize: DeckType.micro, color: DeckPalette.faint),
                    ),
                ],
              ),
            ),
            if (entry.isFolder)
              Icon(Icons.chevron_right, size: 16, color: DeckPalette.faint),
          ],
        ),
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

String _formatDate(DateTime time) {
  final local = time.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}
