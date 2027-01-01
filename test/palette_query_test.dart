// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/palette_query.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parsePaletteQuery', () {
    test('纯文本全部进 terms', () {
      final q = parsePaletteQuery('同步 重试');
      expect(q.terms, ['同步', '重试']);
      expect(q.isEmpty, isFalse);
    });

    test('空输入为空查询（面板显示最近）', () {
      expect(parsePaletteQuery('   ').isEmpty, isTrue);
    });

    test('解析 label/due/is 与中文键、全角冒号', () {
      final q = parsePaletteQuery('label:紧急 due:本周 is:open');
      expect(q.labels, ['紧急']);
      expect(q.due, PaletteDue.week);
      expect(q.done, isFalse);
    });

    test('中文键名和中文冒号也能识别', () {
      final q = parsePaletteQuery('标签：bug 到期：逾期');
      expect(q.labels, ['bug']);
      expect(q.due, PaletteDue.overdue);
    });

    test('同前缀多标签保留为 OR 列表，跨条件为 AND', () {
      final q = parsePaletteQuery('label:紧急 label:线上 board:工作');
      expect(q.labels, ['紧急', '线上']);
      expect(q.board, '工作');
    });

    test('引号内空格作为一个值', () {
      final q = parsePaletteQuery('label:"紧急 bug" 收尾');
      expect(q.labels, ['紧急 bug']);
      expect(q.terms, ['收尾']);
    });

    test('board/stack 别名与数字 id', () {
      final q = parsePaletteQuery('b:42 s:待办');
      expect(q.board, '42');
      expect(q.stack, '待办');
    });

    test('is:done / archived / all 映射', () {
      expect(parsePaletteQuery('is:done').done, isTrue);
      expect(parsePaletteQuery('is:已完成').done, isTrue);
      expect(parsePaletteQuery('is:archived').archived,
          PaletteArchived.only);
      expect(parsePaletteQuery('is:all').archived,
          PaletteArchived.include);
    });

    test('无法识别的前缀整段退回自由词，不吞用户输入', () {
      final q = parsePaletteQuery('foo:bar');
      expect(q.terms, ['foo:bar']);
      expect(q.board, isNull);
    });

    test('未输完的前缀值不产生过滤也不当全文词', () {
      final q = parsePaletteQuery('label:');
      expect(q.labels, isEmpty);
      expect(q.terms, isEmpty);
    });

    test('due 无到期口径', () {
      expect(parsePaletteQuery('due:none').due, PaletteDue.none);
      expect(parsePaletteQuery('due:无到期').due, PaletteDue.none);
    });
  });

  group('tokenizeForFts', () {
    test('连续中文切二元组', () {
      expect(tokenizeForFts('同步重试'), ['同步', '步重', '重试']);
    });

    test('英文数字小写为整词，标点当分隔', () {
      expect(tokenizeForFts('Sync-Retry 42'), ['sync', 'retry', '42']);
    });

    test('中英混合分段', () {
      expect(tokenizeForFts('同步sync'), ['同步', 'sync']);
    });

    test('单字中文保留单字', () {
      expect(tokenizeForFts('同'), ['同']);
    });
  });

  group('FTS 表达式', () {
    test('多词 AND，中文 token 加引号', () {
      final expr = buildFtsMatchExpression(['同步']);
      expect(expr, '("同步")');
    });

    test('英文词加前缀通配以支持子串前缀', () {
      final expr = buildFtsMatchExpression(['syn']);
      expect(expr, '("syn"*)');
    });

    test('多个自由词之间 AND', () {
      final expr = buildFtsMatchExpression(['同步', '重试']);
      expect(expr, contains(' AND '));
      expect(expr!.split('AND').length, 2);
    });

    test('中文多字词按相邻短语构造，词内不拆 AND', () {
      final expr = buildFtsMatchExpression(['同步重试']);
      expect(expr, '("同步 步重 重试")');
    });

    test('含单字中文时返回 null 让调用方走 LIKE', () {
      expect(buildFtsMatchExpression(['同']), isNull);
      expect(buildFtsMatchExpression(['同步', 'x']), isNotNull);
    });
  });

  group('RecentEntry', () {
    test('JSON 往返与去重键', () {
      const e = RecentEntry(
        kind: 'card',
        id: '-7',
        title: '标题',
        subtitle: '板 / 列',
      );
      final back = RecentEntry.fromJson(e.toJson());
      expect(back.kind, 'card');
      expect(back.id, '-7');
      expect(back.title, '标题');
      expect(e.dedupeKey, 'card:-7');
    });
  });
}
