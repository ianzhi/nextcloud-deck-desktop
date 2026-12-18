// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/board_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 界面层的拖动：按住「待办」里的卡片 → 拖到右边「完成」列 → 松手，
/// 看落点是不是 (完成列, 第 0 位)。
///
/// 这里把状态层换成内存实现，只测「手势能不能真把卡片拖过去、落点算得对不对」；
/// 顺序落库和请求体由 move_card_test.dart 覆盖。
void main() {
  const board = DeckBoard(
    id: 7,
    title: '拖动看板',
    stacks: [
      DeckStack(id: 11, title: '待办', boardId: 7, order: 1, cards: [
        DeckCard(
            id: 101,
            stackId: 11,
            title: 'A',
            description: '',
            type: 'plain',
            order: 1,
            lastModified: 1,
            archived: false),
        DeckCard(
            id: 102,
            stackId: 11,
            title: 'B',
            description: '',
            type: 'plain',
            order: 2,
            lastModified: 1,
            archived: false),
      ]),
      DeckStack(id: 12, title: '完成', boardId: 7, order: 2),
    ],
  );

  testWidgets('把卡片从「待办」拖到「完成」列', (tester) async {
    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final calls = <String>[];
    final container = ProviderContainer(overrides: [
      boardProvider.overrideWith((ref) => Stream.value(board)),
      deckActionsProvider.overrideWith(
        (ref) => _RecordingActions(ref, calls),
      ),
      currentBoardIdProvider.overrideWith((ref) => 7),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: BoardView())),
      ),
    );
    await tester.pump();

    expect(find.text('A'), findsOneWidget);
    expect(find.text('完成'), findsOneWidget);

    final start = tester.getCenter(find.text('A'));
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(const Offset(0, 10));
    await tester.pump(const Duration(milliseconds: 20));
    // 往右挪进第二列，再往下一点，避开自己列的落点。
    await gesture.moveBy(const Offset(320, 0));
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 400));

    expect(calls, hasLength(1));
    expect(calls.single, 'A -> 完成 @0');
  });

  testWidgets('同列里把 B 拖到 A 上面，落到第 0 位', (tester) async {
    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final calls = <String>[];
    final container = ProviderContainer(overrides: [
      boardProvider.overrideWith((ref) => Stream.value(board)),
      deckActionsProvider.overrideWith(
        (ref) => _RecordingActions(ref, calls),
      ),
      currentBoardIdProvider.overrideWith((ref) => 7),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: BoardView())),
      ),
    );
    await tester.pump();

    final from = tester.getCenter(find.text('B'));
    final to = tester.getCenter(find.text('A'));
    final gesture = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(const Offset(0, -10));
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(Offset(0, to.dy - from.dy));
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 400));

    expect(calls, hasLength(1));
    expect(calls.single, 'B -> 待办 @0');
  });
}

class _RecordingActions extends DeckActions {
  _RecordingActions(super.ref, this.calls);

  final List<String> calls;

  @override
  Future<bool> moveCard(
    DeckBoard board,
    DeckCard card,
    DeckStack toStack, {
    int? index,
  }) async {
    calls.add('${card.title} -> ${toStack.title} @${index ?? -1}');
    return true;
  }
}
