// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/saved_view_record.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/card_filters.dart';

/// 一块看板下保存的视图（解析后的领域模型）。
class SavedViewDef {
  const SavedViewDef({
    required this.id,
    required this.boardId,
    required this.name,
    required this.filters,
    required this.mode,
    required this.sortIndex,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final int boardId;
  final String name;
  final CardFilters filters;
  final BoardViewMode mode;
  final int sortIndex;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// 把存储行解析成 [SavedViewDef]；筛选 JSON 损坏时返回 null，
/// 由列表过滤掉，而不是让整块看板的视图菜单打不开。
SavedViewDef? decodeSavedView(SavedViewRecord record) {
  if (record.id == null) return null;
  try {
    final raw = jsonDecode(record.filterJson);
    if (raw is! Map<String, dynamic>) return null;
    return SavedViewDef(
      id: record.id!,
      boardId: record.boardId,
      name: record.name,
      filters: CardFilters.fromJson(raw),
      mode: BoardViewMode.values.asNameMap()[record.viewMode] ??
          BoardViewMode.columns,
      sortIndex: record.sortIndex,
      createdAt: record.createdAt,
      updatedAt: record.updatedAt,
    );
  } catch (_) {
    return null;
  }
}

/// 当前看板的已保存视图列表。写操作后由 UI `invalidate` 刷新。
final savedViewsProvider = FutureProvider.autoDispose
    .family<List<SavedViewDef>, int>((ref, boardId) async {
  final store = ref.watch(localStoreProvider);
  if (store == null) return const [];
  final rows = await store.readSavedViews(boardId);
  return rows
      .map(decodeSavedView)
      .whereType<SavedViewDef>()
      .toList(growable: false);
});

/// 当前正在查看的已保存视图及其「应用时快照」。
///
/// 快照存的是净化（剔除失效标签）后真正生效的条件与模式，用来做脏判定；
/// 用户手动改条件不会自动覆盖已存视图，必须显式「更新 / 另存为」。
class ActiveSavedView {
  const ActiveSavedView({
    required this.viewId,
    required this.boardId,
    required this.name,
    required this.filters,
    required this.mode,
  });

  final int viewId;
  final int boardId;
  final String name;
  final CardFilters filters;
  final BoardViewMode mode;

  ActiveSavedView copyWith(
      {String? name, CardFilters? filters, BoardViewMode? mode}) {
    return ActiveSavedView(
      viewId: viewId,
      boardId: boardId,
      name: name ?? this.name,
      filters: filters ?? this.filters,
      mode: mode ?? this.mode,
    );
  }
}

/// 激活视图会话。切看板时由看板切换逻辑（`selectBoard`）随筛选一起清空。
final activeSavedViewProvider = StateProvider<ActiveSavedView?>((ref) => null);

/// 当前筛选 / 模式相对已存快照是否有未保存修改。没有激活视图时恒为 false。
final savedViewDirtyProvider = Provider<bool>((ref) {
  final active = ref.watch(activeSavedViewProvider);
  if (active == null) return false;
  final filters = ref.watch(cardFiltersProvider);
  final mode = ref.watch(boardViewModeProvider);
  return active.filters != filters || active.mode != mode;
});

/// 应用视图前剔除看板上已经不存在的标签 id。
///
/// 返回净化后的条件与被剔除的标签数量（调用方据此 toast 提示）。
/// 负责人条件不做剔除：成员是动态的，离开后条件自然无命中，且「未指派 / 我」
/// 是特殊键，无法只凭看板标签那样的静态集合判定。
(CardFilters, int) sanitizeViewFilters(CardFilters filters, DeckBoard board) {
  final validIds = board.labels.map((label) => label.id).toSet();
  final kept = filters.labels.where(validIds.contains).toSet();
  final dropped = filters.labels.length - kept.length;
  if (dropped == 0) return (filters, 0);
  return (filters.copyWith(labels: kept), dropped);
}

/// 保存视图的写入入口：序列化 + 落库。不持有 [Ref]，列表刷新由调用方
/// `invalidate(savedViewsProvider(boardId))` 完成。
class SavedViewRepository {
  SavedViewRepository(this._store);

  final LocalStore? _store;

  Future<int> create({
    required int boardId,
    required String name,
    required CardFilters filters,
    required BoardViewMode mode,
  }) async {
    final store = _store;
    if (store == null) return -1;
    final now = DateTime.now();
    return store.insertSavedView(
      SavedViewRecord(
        boardId: boardId,
        name: name,
        filterJson: jsonEncode(filters.toJson()),
        viewMode: mode.name,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> updateContent(
    int viewId, {
    required CardFilters filters,
    required BoardViewMode mode,
  }) async {
    await _store?.updateSavedView(
      viewId,
      filterJson: jsonEncode(filters.toJson()),
      viewMode: mode.name,
    );
  }

  Future<void> rename(int viewId, String name) async {
    await _store?.updateSavedView(viewId, name: name);
  }

  Future<void> delete(int viewId) async {
    await _store?.deleteSavedView(viewId);
  }
}

final savedViewRepositoryProvider = Provider<SavedViewRepository>(
  (ref) => SavedViewRepository(ref.watch(localStoreProvider)),
);
