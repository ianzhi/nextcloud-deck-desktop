// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/nextcloud_files.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/core.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';

String _stripSlash(String p) {
  var v = p.trim();
  while (v.startsWith('/')) {
    v = v.substring(1);
  }
  while (v.endsWith('/')) {
    v = v.substring(0, v.length - 1);
  }
  return v;
}

String _displayPath(String path, String rootLabel) =>
    path.isEmpty ? rootLabel : '/$path';

/// 网盘同步目录选择器：逐级浏览当前账号的 Nextcloud 文件，可新建文件夹。
///
/// 返回带前导 `/` 的目录路径；用户取消返回 null。手动输入的路径不要求
/// 此刻存在——同步时 `ensurePath` 会逐级创建。
class PomoFolderPicker extends ConsumerStatefulWidget {
  const PomoFolderPicker({
    super.key,
    required this.initialDir,
    required this.defaultDir,
  });

  final String initialDir;
  final String defaultDir;

  @override
  ConsumerState<PomoFolderPicker> createState() => _PomoFolderPickerState();
}

class _PomoFolderPickerState extends ConsumerState<PomoFolderPicker> {
  late String _path = _stripSlash(widget.initialDir);
  AsyncValue<List<NcEntry>> _entries = const AsyncValue.loading();
  NextcloudFiles? _files;
  bool _initialFallbackTried = false;

  @override
  void initState() {
    super.initState();
    // 第一帧后再读 provider，避免构造期 ref 操作。
    Future.microtask(() => _load(_path));
  }

  Future<void> _load(String path) async {
    final files = ref.read(filesBrowserProvider);
    _files = files;
    if (files == null) {
      setState(() => _entries = const AsyncValue.data([]));
      return;
    }
    setState(() {
      _path = path;
      _entries = const AsyncValue.loading();
    });
    try {
      final list = await files.list(path);
      if (!mounted) return;
      setState(() => _entries = AsyncValue.data(list));
    } catch (e, st) {
      // 默认目录可能还没创建（404）：第一次失败退回根目录，而不是把用户卡死。
      if (!_initialFallbackTried && path.isNotEmpty) {
        _initialFallbackTried = true;
        await _load('');
        return;
      }
      if (!mounted) return;
      setState(() => _entries = AsyncValue.error(e, st));
    }
  }

  void _enter(NcEntry entry) {
    if (!entry.isFolder) return;
    _initialFallbackTried = true;
    _load(entry.path);
  }

  void _up() {
    if (_path.isEmpty) return;
    final cut = _path.lastIndexOf('/');
    _load(cut <= 0 ? '' : _path.substring(0, cut));
  }

  Future<void> _createFolder() async {
    final s = context.s;
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DeckPalette.surface,
        title: Text(s.pomoFolderNew,
            style: TextStyle(fontSize: 15, color: DeckPalette.text)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(fontSize: 13, color: DeckPalette.text),
          decoration: InputDecoration(
            hintText: s.pomoFolderNewHint,
            hintStyle: TextStyle(color: DeckPalette.faint),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () {
              final n = controller.text.trim();
              if (n.isEmpty || n.contains('/')) return;
              Navigator.of(ctx).pop(n);
            },
            child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty || _files == null) return;
    try {
      final target = _path.isEmpty ? name : '$_path/$name';
      await _files!.createFolder(target);
      await _load(_path);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.pomoFolderCreateFailed)),
        );
      }
    }
  }

  Future<void> _manualPath() async {
    final s = context.s;
    final controller = TextEditingController(text: '/$_path');
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DeckPalette.surface,
        title: Text(s.pomoFolderManual,
            style: TextStyle(fontSize: 15, color: DeckPalette.text)),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(fontSize: 13, color: DeckPalette.text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(MaterialLocalizations.of(ctx).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
          ),
        ],
      ),
    );
    if (saved == null) return;
    if (!mounted) return;
    Navigator.of(context).pop(saved.isEmpty ? '/' : saved);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final folders = (_entries.valueOrNull ?? const <NcEntry>[])
        .where((e) => e.isFolder)
        .toList();

    return Dialog(
      backgroundColor: DeckPalette.bg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.pomoFolderTitle,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: DeckPalette.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _displayPath(_path, s.pomoFolderRoot),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 11.5, color: DeckPalette.faint),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: s.pomoFolderNew,
                    icon: const Icon(Icons.create_new_folder_outlined, size: 19),
                    color: DeckPalette.sub,
                    onPressed: _createFolder,
                  ),
                  IconButton(
                    tooltip: s.pomoFolderManual,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    color: DeckPalette.sub,
                    onPressed: _manualPath,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 19),
                    color: DeckPalette.sub,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: DeckPalette.divider),
            Flexible(
              child: _entries.when(
                loading: () => const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                error: (e, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      '${s.pomoFolderLoadFailed}\n$e',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 12.5, color: DeckPalette.danger),
                    ),
                  ),
                ),
                data: (_) {
                  if (folders.isEmpty) {
                    return Center(
                      child: Text(
                        s.pomoFolderEmpty,
                        style: TextStyle(
                            fontSize: 12.5, color: DeckPalette.faint),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: folders.length + (_path.isNotEmpty ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (_path.isNotEmpty && i == 0) {
                        return ListTile(
                          dense: true,
                          leading: Icon(Icons.arrow_upward,
                              size: 18, color: DeckPalette.sub),
                          title: Text('..',
                              style: TextStyle(
                                  fontSize: 13.5, color: DeckPalette.text)),
                          onTap: _up,
                        );
                      }
                      final offset = _path.isNotEmpty ? 1 : 0;
                      final entry = folders[i - offset];
                      return ListTile(
                        dense: true,
                        leading: Icon(Icons.folder_outlined,
                            size: 19, color: DeckPalette.accent),
                        title: Text(
                          entry.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13.5, color: DeckPalette.text),
                        ),
                        trailing: Icon(Icons.chevron_right,
                            size: 18, color: DeckPalette.faint),
                        onTap: () => _enter(entry),
                      );
                    },
                  );
                },
              ),
            ),
            Divider(height: 1, color: DeckPalette.divider),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(widget.defaultDir),
                    child: Text(s.pomoFolderResetDefault),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(MaterialLocalizations.of(context)
                        .cancelButtonLabel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: DeckPalette.accent,
                    ),
                    onPressed: () =>
                        Navigator.of(context).pop('/$_path'),
                    child: Text(s.pomoFolderSelectHere),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 弹出目录选择器；取消返回 null。
Future<String?> showPomoFolderPicker(
  BuildContext context, {
  required String initialDir,
  required String defaultDir,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => PomoFolderPicker(
      initialDir: initialDir,
      defaultDir: defaultDir,
    ),
  );
}
