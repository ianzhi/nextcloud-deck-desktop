// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_nc_deck/src/ui/widgets/avatar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'support/board_override.dart';

/// 卡片右下角的负责人头像：一个人也显示，多人叠着排，超过 4 个收成「+N」。
void main() {
  const account = DeckAccount(
    id: 'https://pan.example.com|ianzhi',
    baseUrl: 'https://pan.example.com',
    username: 'ianzhi',
    appPassword: 'secret',
  );

  DeckCard card(int id, String title, {List<String> assigned = const []}) =>
      DeckCard(
        id: id,
        stackId: 11,
        title: title,
        description: '',
        type: 'plain',
        order: id,
        lastModified: 1,
        archived: false,
        assignedUsers: assigned,
      );

  final board = DeckBoard(
    id: 7,
    title: '负责人看板',
    stacks: [
      DeckStack(id: 11, title: '待办', boardId: 7, order: 1, cards: [
        card(101, '两个人一起做', assigned: const ['ianzhi', 'amy']),
        card(102, '没人认领'),
        card(103, '就我一个', assigned: const ['ianzhi']),
      ]),
    ],
  );

  const participants = [
    DeckBoardParticipant(uid: 'ianzhi', displayName: 'Ian', owner: true),
    DeckBoardParticipant(uid: 'amy', displayName: 'Amy'),
  ];

  Future<void> pumpBoard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [
      boardOverride(board),
      currentBoardIdProvider.overrideWith((ref) => 7),
      activeAccountProvider.overrideWith((ref) => account),
      boardParticipantsProvider(7).overrideWith((ref) async => participants),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: BoardView())),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('只有负责人的卡片才显示头像，一个人也显示', (tester) async {
    await pumpBoard(tester);

    final stacks = find.byType(AssigneeAvatarStack);
    expect(stacks, findsNWidgets(2), reason: '两张卡有负责人，第三张没有');

    // 单人头像：这张卡里正好一个 UserAvatar，且没有「+N」。
    final singleCard = find
        .ancestor(of: find.text('就我一个'), matching: find.byType(Material))
        .first;
    expect(
      find.descendant(of: singleCard, matching: find.byType(UserAvatar)),
      findsNWidgets(1),
    );
    expect(find.descendant(of: singleCard, matching: find.text('+0')), findsNothing);
    expect(find.textContaining('+'), findsNothing);
  });

  testWidgets('多人叠放，头像贴在卡片右下角', (tester) async {
    await pumpBoard(tester);

    final stack = find.byType(AssigneeAvatarStack).first;
    expect(
      find.descendant(of: stack, matching: find.byType(UserAvatar)),
      findsNWidgets(2),
      reason: 'ianzhi + amy 两个头像',
    );

    // 叠放：第二个头像压在第一个上，但整体宽度小于两个头像之和。
    final avatars = find.descendant(of: stack, matching: find.byType(UserAvatar));
    final first = tester.getRect(avatars.at(0));
    final second = tester.getRect(avatars.at(1));
    expect(second.left, lessThan(first.right), reason: '两个头像要重叠');
    expect(second.left, greaterThan(first.left));

    // 右下角：靠卡片右侧（不是左对齐），落在卡片下半部分。
    final cardRect = tester.getRect(find
        .ancestor(of: stack, matching: find.byType(Material))
        .first);
    final stackRect = tester.getRect(stack);
    expect(stackRect.left, greaterThan(cardRect.center.dx),
        reason: '头像必须在卡片右半边，不能左对齐');
    expect(cardRect.right - stackRect.right, lessThan(60),
        reason: '贴住内容列右边（右侧只有卡片菜单按钮的宽度）');
    expect(stackRect.center.dy, greaterThan(cardRect.center.dy));
  });

  testWidgets('超过 4 个人收成「+N」', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: AssigneeAvatarStack(
            account: null,
            assignees: {
              'a': 'A',
              'b': 'B',
              'c': 'C',
              'd': 'D',
              'e': 'E',
              'f': 'F',
            },
          ),
        ),
      ),
    ));
    await tester.pump();

    expect(find.byType(UserAvatar), findsNWidgets(4));
    expect(find.text('+2'), findsOneWidget);
  });
}
