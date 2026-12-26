// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/card/attachment_source.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 附件页只有一个「+」入口，点开是来源选择（本机 / 网盘）。
void main() {
  const card = DeckCard(
    id: 101,
    stackId: 11,
    title: 'A',
    description: '',
    type: 'plain',
    order: 1,
    lastModified: 1,
    archived: false,
  );
  const board = DeckBoard(
    id: 7,
    title: '看板',
    stacks: [
      DeckStack(id: 11, title: '待办', boardId: 7, order: 1, cards: [card]),
    ],
  );

  Future<void> pumpCard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [
      attachmentsProvider(card.id).overrideWith((ref) async =>
          const <DeckAttachment>[]),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: const CardDetailPage(board: board, card: card),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('附件页「+」弹出本机/网盘两个来源', (tester) async {
    await pumpCard(tester);

    await tester.tap(find.byType(Tab).at(1));
    await tester.pumpAndSettle();

    // 空的附件页不再引导去网页端。
    expect(find.text('添加附件'), findsWidgets);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    expect(find.byType(AttachmentSource), findsNothing); // 枚举不是 widget
    expect(find.text('从本机选择'), findsOneWidget);
    expect(find.text('从网盘选择'), findsOneWidget);
  });
}
