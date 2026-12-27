// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_nc_deck/src/state/deck_actions.dart';
import 'support/board_override.dart';

/// 「添加卡片」的输入框必须收得回去。
///
/// 之前的问题：点开以后只能等提交成功才清空，而且清空后仍然停在输入状态，
/// 整列底部一直挂着一个输入框，没法回到「添加卡片」按钮。
void main() {
  const board = DeckBoard(
    id: 7,
    title: '测试看板',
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
      ]),
    ],
  );

  Future<void> pumpBoard(WidgetTester tester) async {
    // 「点别处就失焦」只在桌面平台触发，测试默认跑在 android 上不会发生。
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [
      boardOverride(board),
      deckActionsProvider.overrideWith((ref) => _SilentActions(ref)),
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
  }

  testWidgets('点「添加卡片」展开，按 Esc 收起', (tester) async {
    await pumpBoard(tester);

    await tester.tap(find.text('添加卡片'));
    await tester.pump();
    expect(find.text('卡片标题，回车添加'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('卡片标题，回车添加'), findsNothing);
    expect(find.text('添加卡片'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('再点「添加卡片」能重新展开并聚焦', (tester) async {
    await pumpBoard(tester);

    await tester.tap(find.text('添加卡片'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    await tester.tap(find.text('添加卡片'));
    await tester.pump();
    expect(find.text('卡片标题，回车添加'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });
}

class _SilentActions extends DeckActions {
  _SilentActions(super.ref);

  @override
  Future<bool> createCard(DeckStack stack, String title) async => true;
}
