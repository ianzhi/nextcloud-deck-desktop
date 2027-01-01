// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_actions.dart';

/// 命令面板的数据门面：检索、最近记录、索引重建。
///
/// 跳转（切看板 + 展开卡片详情）依赖 BuildContext，留在 UI 层；这里只负责
/// 取数和 [LocalStore] 转发，未登录 / 无可用空间时统一返回空。
mixin PaletteActions on ActionsBase {
  Future<List<PaletteCardHit>> searchPaletteCards(PaletteQuery query) async {
    final store = _store;
    if (store == null) return const [];
    return store.searchPaletteCards(query);
  }

  Future<List<PaletteBoardHit>> searchPaletteBoards(String text) async {
    final store = _store;
    if (store == null) return const [];
    return store.searchPaletteBoards(text);
  }

  Future<List<RecentEntry>> readRecentPalette() async {
    final store = _store;
    if (store == null) return const [];
    return store.readRecentPalette();
  }

  Future<void> pushRecentPalette(RecentEntry entry) async {
    final store = _store;
    if (store == null) return;
    await store.pushRecentPalette(entry);
  }

  Future<void> clearRecentPalette() async {
    final store = _store;
    if (store == null) return;
    await store.clearRecentPalette();
  }

  Future<int> rebuildSearchIndex() async {
    final store = _store;
    if (store == null) return 0;
    return store.rebuildSearchIndex();
  }

  /// 当前缓存库是否支持 FTS5（不支持时界面提示正在使用兼容搜索）。
  bool get isSearchIndexSupported => _store?.ftsSupported ?? true;
}
