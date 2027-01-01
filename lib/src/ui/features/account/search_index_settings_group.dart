// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';

/// 设置页里的「搜索索引」组：手动重建命令面板的本地全文索引。
///
/// 索引是可随时重建的派生数据（卡片正文 / 评论 / 标签），正常使用由写入钩子
/// 增量维护，这里只在索引损坏、老版本升级后异常或搜索结果不对时给一个自愈入口。
/// 系统 SQLite 不带 FTS5 时显示兼容模式说明，重建按钮仍可点（会走一遍并降级）。
class SearchIndexSettingsGroup extends ConsumerStatefulWidget {
  const SearchIndexSettingsGroup({super.key});

  @override
  ConsumerState<SearchIndexSettingsGroup> createState() =>
      _SearchIndexSettingsGroupState();
}

class _SearchIndexSettingsGroupState
    extends ConsumerState<SearchIndexSettingsGroup> {
  bool _rebuilding = false;

  Future<void> _rebuild() async {
    if (_rebuilding) return;
    setState(() => _rebuilding = true);
    final count =
        await ref.read(deckActionsProvider).rebuildSearchIndex();
    if (!mounted) return;
    setState(() => _rebuilding = false);
    context.toastSuccess(context.s.paletteRebuildDone(count));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final supported =
        ref.read(deckActionsProvider).isSearchIndexSupported;

    return DeckGroup(
      label: s.paletteIndexTitle,
      hint: s.paletteIndexSubtitle,
      children: [
        DeckRow(
          icon: Icons.manage_search_outlined,
          title: s.paletteRebuild,
          hint: supported ? s.paletteLocalOnly : s.paletteIndexCompat,
          trailing: _rebuilding
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 1.8),
                )
              : DeckLinkButton(
                  label: s.paletteRebuild,
                  onTap: _rebuild,
                ),
          onTap: _rebuilding ? null : _rebuild,
        ),
      ],
    );
  }
}
