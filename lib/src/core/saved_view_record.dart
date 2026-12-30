// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 保存的视图：某块看板下「一组筛选条件 + 看板模式」的本地预设。
///
/// 只存在本机、按账号分库（见 `saved_views` 表），不随看板同步到服务器。
/// [filterJson] 是筛选条件序列化后的原始 JSON 字符串——core 存储层不依赖
/// 状态层的 `CardFilters`，避免 `core -> state` 的反向依赖；序列化与解析
/// 由状态层负责。
class SavedViewRecord {
  const SavedViewRecord({
    this.id,
    required this.boardId,
    required this.name,
    required this.filterJson,
    required this.viewMode,
    this.sortIndex = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  /// 本地自增 id；尚未入库时为 null。
  final int? id;
  final int boardId;
  final String name;

  /// `CardFilters.toJson()` 编码后的字符串。
  final String filterJson;

  /// `BoardViewMode.name`（columns / due / timeline）。
  final String viewMode;

  /// 预留：用户手动排序。首版按创建顺序展示，不提供拖拽。
  final int sortIndex;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toRow() => {
        'id': id,
        'board_id': boardId,
        'name': name,
        'filter_json': filterJson,
        'view_mode': viewMode,
        'sort_index': sortIndex,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory SavedViewRecord.fromRow(Map<String, Object?> row) {
    return SavedViewRecord(
      id: row['id'] as int?,
      boardId: row['board_id'] as int,
      name: row['name'] as String? ?? '',
      filterJson: row['filter_json'] as String? ?? '{}',
      viewMode: row['view_mode'] as String? ?? 'columns',
      sortIndex: row['sort_index'] as int? ?? 0,
      createdAt: DateTime.tryParse(row['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  SavedViewRecord copyWith({
    int? id,
    String? name,
    String? filterJson,
    String? viewMode,
    int? sortIndex,
    DateTime? updatedAt,
  }) {
    return SavedViewRecord(
      id: id ?? this.id,
      boardId: boardId,
      name: name ?? this.name,
      filterJson: filterJson ?? this.filterJson,
      viewMode: viewMode ?? this.viewMode,
      sortIndex: sortIndex ?? this.sortIndex,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
