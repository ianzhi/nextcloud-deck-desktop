// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_nc_deck/src/state/deck_actions.dart';
import 'support/board_override.dart';

/// Deck 的完成状态是 `done` 时间戳：写回、清除、磁贴渲染、快捷菜单都要对上。
void main() {
  DeckCard card({DateTime? done, DateTime? due}) => DeckCard(
        id: 201,
        stackId: 21,
        title: '收尾工作',
        description: '描述',
        type: 'plain',
        order: 1,
        lastModified: 1,
        archived: false,
        done: done,
        dueDate: due,
      );

  group('模型', () {
    test('done 有值即已完成', () {
      expect(card().isDone, isFalse);
      expect(card(done: DateTime(2026, 12, 19)).isDone, isTrue);
    });

    test('写回请求体每次都带 done，完成后有值、取消后为 null', () {
      final done = DateTime.utc(2026, 12, 19, 2);
      final body = card(done: done).toWriteBody(ownerFallback: 'ianzhi');
      expect(body['done'], '2026-12-19T02:00:00.000Z');

      final cleared = card(done: done)
          .copyWith(clearDone: true)
          .toWriteBody(ownerFallback: 'ianzhi');
      expect(cleared.containsKey('done'), isTrue);
      expect(cleared['done'], isNull);
    });

    test('已完成的卡不再算过期，哪怕到期日已经过去', () {
      final due = DateTime.now().subtract(const Duration(days: 3));
      expect(card(due: due).isOverdue, isTrue);
      expect(card(due: due, done: DateTime.now()).isOverdue, isFalse);
    });
  });

  group('界面', () {
    final board = DeckBoard(
      id: 7,
      title: '完成态看板',
      stacks: [
        DeckStack(id: 21, title: '进行中', boardId: 7, order: 1, cards: [
          card(done: DateTime(2026, 12, 19, 10, 30)),
        ]),
        const DeckStack(id: 22, title: '收件箱', boardId: 7, order: 2),
      ],
    );

    Future<ProviderContainer> pumpBoard(
      WidgetTester tester,
      List<String> calls,
    ) async {
      tester.view.physicalSize = const Size(1100, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(overrides: [
        boardOverride(board),
        currentBoardIdProvider.overrideWith((ref) => 7),
        deckActionsProvider
            .overrideWith((ref) => _RecordingActions(ref, calls)),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: BoardView())),
        ),
      );
      await tester.pump();
      return container;
    }

    testWidgets('已完成的卡片标题划线并显示「已完成」', (tester) async {
      await pumpBoard(tester, []);

      expect(find.text('已完成'), findsOneWidget);
      final title = tester.widget<Text>(find.text('收尾工作'));
      expect(title.style?.decoration, TextDecoration.lineThrough);
    });

    testWidgets('卡片菜单里能标记完成 / 取消完成', (tester) async {
      final calls = <String>[];
      await pumpBoard(tester, calls);

      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      // 已完成 → 菜单显示「取消完成」
      expect(find.text('取消完成'), findsOneWidget);
      await tester.tap(find.text('取消完成'));
      await tester.pumpAndSettle();

      expect(calls, ['完成状态 -> false']);
    });
  });
}

/// 只记录完成状态被改成什么，不碰网络。
class _RecordingActions extends DeckActions {
  _RecordingActions(super.ref, this.calls);

  final List<String> calls;

  @override
  Future<bool> setCardDone(DeckBoard board, DeckCard card, bool done) async {
    calls.add('完成状态 -> $done');
    return true;
  }
}
