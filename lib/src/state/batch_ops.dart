// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 批量选择 / 批量操作的纯逻辑：区间选择、标签集合运算、顺序执行与结果聚合。
///
/// 这里不依赖 Flutter、不发网络请求：真正的写操作由 UI 层传入（复用单卡
/// action 与离线队列），本文件只负责「按什么顺序跑、哪些算跳过/失败、
/// 失败的是哪几张」，方便单元测试覆盖幂等与重试。
library;

/// 单张卡片在一次批量动作里的结果。
enum BatchItemOutcome {
  /// 已提交（本地落库 / 进入离线队列都算）。
  success,

  /// 无需变更，例如卡片本来就在目标列、要加的标签本来就都在。
  skipped,

  /// 提交失败（未登录、本地库不可用等同步可判定的失败；网络重放失败由
  /// 离线队列与同步中心负责，不在此列）。
  failed,
}

/// 一批操作跑完后的汇总。
class BatchRunResult<T> {
  const BatchRunResult({
    this.succeeded = const [],
    this.skipped = const [],
    this.failed = const [],
  });

  /// 成功（已提交）的条目。
  final List<T> succeeded;

  /// 因无需变更而跳过的条目。
  final List<T> skipped;

  /// 同步判定失败的条目，可用于「仅重试失败项」。
  final List<T> failed;

  int get total => succeeded.length + skipped.length + failed.length;
  int get successCount => succeeded.length;
  int get skippedCount => skipped.length;
  int get failedCount => failed.length;

  bool get hasFailure => failed.isNotEmpty;
}

/// 按顺序对 [items] 执行 [op]，逐条回调进度。
///
/// 不做并发：卡片写操作共享同一套乐观更新与离线队列，并发会让同板卡片的
/// 顺序/标签更新互相覆盖。单条抛异常按失败收集，不中断整批。
Future<BatchRunResult<T>> runBatch<T>({
  required List<T> items,
  required Future<BatchItemOutcome> Function(T item) op,
  void Function(int done, int total, T current)? onProgress,
}) async {
  final succeeded = <T>[];
  final skipped = <T>[];
  final failed = <T>[];

  var done = 0;
  for (final item in items) {
    onProgress?.call(done, items.length, item);
    BatchItemOutcome outcome;
    try {
      outcome = await op(item);
    } catch (_) {
      outcome = BatchItemOutcome.failed;
    }
    switch (outcome) {
      case BatchItemOutcome.success:
        succeeded.add(item);
      case BatchItemOutcome.skipped:
        skipped.add(item);
      case BatchItemOutcome.failed:
        failed.add(item);
    }
    done += 1;
    onProgress?.call(done, items.length, item);
  }
  return BatchRunResult<T>(
    succeeded: succeeded,
    skipped: skipped,
    failed: failed,
  );
}

/// Shift 连选：以 [anchorId] 为锚点，选中它到 [targetId] 在当前板扁平顺序
/// （按列、列内 order）之间的全部 id，并与 [current] 合并。
///
/// 锚点缺失（例如刚用键盘 Shift 但没有上次点选）时退化为「保留现有 + 目标」。
/// 锚点或目标已不在列表（被删/被筛掉）时同样不崩溃，只做加选。
Set<int> shiftIdRangeSelection({
  required List<int> orderedIds,
  required int? anchorId,
  required int targetId,
  required Set<int> current,
}) {
  final next = Set<int>.from(current);
  final anchor = anchorId == null ? -1 : orderedIds.indexOf(anchorId);
  final target = orderedIds.indexOf(targetId);

  if (anchor < 0 || target < 0) {
    next.add(targetId);
    return next;
  }

  final lo = anchor < target ? anchor : target;
  final hi = anchor < target ? target : anchor;
  for (var i = lo; i <= hi; i++) {
    next.add(orderedIds[i]);
  }
  return next;
}

/// 批量加标签：把 [picked] 并入 [current]（并集），返回新的标签 id 集合。
Set<int> addLabelIds(Iterable<int> current, Iterable<int> picked) {
  return Set<int>.from(current)..addAll(picked);
}

/// 批量移除标签：从 [current] 中摘除 [picked]（差集）。
Set<int> removeLabelIds(Iterable<int> current, Iterable<int> picked) {
  final remove = picked.toSet();
  return current.where((id) => !remove.contains(id)).toSet();
}
