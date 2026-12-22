// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderBox;
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/my_day.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/my_day_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 「我的一天」的卡片标题：手机上要整段换行，不截成一行。
void main() {
  const longTitle =
      '这一条标题故意写得很长很长，手机上要能整段换行显示，而不是被截成一行加省略号';

  DeckCard card(int id, String title, {DateTime? due}) => DeckCard(
        id: id,
        stackId: 11,
        title: title,
        description: '',
        type: 'plain',
        order: id,
        lastModified: 1,
        archived: false,
        dueDate: due,
      );

  final board = DeckBoard(
    id: 1,
    title: '亚马逊运营',
    color: '0082c9',
    stacks: [
      DeckStack(id: 11, title: '待办', boardId: 1, order: 1, cards: const []),
    ],
  );

  final item = MyDayItem(
    board: board,
    stack: board.stacks.first,
    card: card(1, longTitle, due: DateTime.now()),
  );

  testWidgets('长标题整段换行', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [
      myDayProvider.overrideWith((ref) async => MyDay(today: [item])),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: MyDayView())),
    ));
    await tester.pumpAndSettle();

    final finder = find.text(longTitle);
    expect(finder, findsOneWidget);

    final text = tester.widget<Text>(finder);
    expect(text.maxLines, isNull);
    expect(text.overflow, isNull);

    // 手机宽度下真的折了行：高度明显超过一行。
    final box = tester.renderObject<RenderBox>(finder);
    expect(box.size.height, greaterThan(24));
  });
}
