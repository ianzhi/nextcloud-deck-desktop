// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_nc_deck/src/state/batch_ops.dart';

void main() {
  group('shiftIdRangeSelection', () {
    const ids = [10, 11, 12, 13, 14];

    test('选中锚点到目标之间的区间', () {
      final result = shiftIdRangeSelection(
        orderedIds: ids,
        anchorId: 11,
        targetId: 13,
        current: const {},
      );
      expect(result, {11, 12, 13});
    });

    test('反向连选同样取区间', () {
      final result = shiftIdRangeSelection(
        orderedIds: ids,
        anchorId: 13,
        targetId: 11,
        current: const {},
      );
      expect(result, {11, 12, 13});
    });

    test('与已有多选合并，不丢掉 ⌘ 加选的卡片', () {
      final result = shiftIdRangeSelection(
        orderedIds: ids,
        anchorId: 12,
        targetId: 12,
        current: const {99},
      );
      expect(result, {99, 12});
    });

    test('锚点缺失时退化为加选目标', () {
      final result = shiftIdRangeSelection(
        orderedIds: ids,
        anchorId: null,
        targetId: 13,
        current: const {1},
      );
      expect(result, {1, 13});
    });

    test('目标已不在列表时只加目标，不崩溃', () {
      final result = shiftIdRangeSelection(
        orderedIds: ids,
        anchorId: 11,
        targetId: 999,
        current: const {},
      );
      expect(result, {999});
    });
  });

  group('标签集合运算', () {
    test('添加是并集且去重', () {
      expect(addLabelIds([1, 2], [2, 3]), {1, 2, 3});
    });

    test('移除是差集，原本没有的不受影响', () {
      expect(removeLabelIds([1, 2, 3], [2, 9]), {1, 3});
    });
  });

  group('runBatch', () {
    test('顺序执行并统计成功/跳过/失败', () async {
      final processed = <int>[];
      final result = await runBatch<int>(
        items: const [1, 2, 3, 4],
        op: (item) async {
          processed.add(item);
          return switch (item) {
            1 => BatchItemOutcome.success,
            2 => BatchItemOutcome.skipped,
            3 => BatchItemOutcome.failed,
            _ => BatchItemOutcome.success,
          };
        },
      );

      // 严格顺序，不并发。
      expect(processed, [1, 2, 3, 4]);
      expect(result.successCount, 2);
      expect(result.skippedCount, 1);
      expect(result.failedCount, 1);
      expect(result.skipped, [2]);
      expect(result.failed, [3]);
    });

    test('单条抛异常按失败收集，不中断整批', () async {
      final result = await runBatch<int>(
        items: const [1, 2],
        op: (item) async {
          if (item == 1) throw StateError('boom');
          return BatchItemOutcome.success;
        },
      );
      expect(result.failed, [1]);
      expect(result.succeeded, [2]);
    });

    test('进度回调从 0 走到 total', () async {
      final ticks = <String>[];
      await runBatch<int>(
        items: const [1, 2],
        op: (_) async => BatchItemOutcome.success,
        onProgress: (done, total, current) => ticks.add('$done/$total'),
      );
      // 每张卡开始与结束各回调一次。
      expect(ticks, ['0/2', '1/2', '1/2', '2/2']);
    });

    test('仅重试失败项时成功项不重复执行', () async {
      var attemptsOnThree = 0;
      final first = await runBatch<int>(
        items: const [1, 2, 3],
        op: (item) async {
          if (item == 3) {
            attemptsOnThree += 1;
            return BatchItemOutcome.failed;
          }
          return BatchItemOutcome.success;
        },
      );
      expect(first.succeeded, [1, 2]);
      expect(first.failed, [3]);

      // 模拟用户点「仅重试失败项」：只把 failed 再喂回去。
      final retry = await runBatch<int>(
        items: first.failed,
        op: (item) async {
          attemptsOnThree += 1;
          return BatchItemOutcome.success;
        },
      );
      expect(retry.succeeded, [3]);
      expect(attemptsOnThree, 2); // 首次 + 重试，1/2 没有被重跑。
    });
  });
}
