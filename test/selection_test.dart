// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _account = DeckAccount(
  id: 'https://offline.example|ianzhi',
  baseUrl: 'http://127.0.0.1:9',
  username: 'ianzhi',
  appPassword: 'secret',
);

const _board = DeckBoard(
  id: 7,
  title: '多选看板',
  stacks: [
    DeckStack(id: 11, title: '待办', boardId: 7, order: 1, cards: [
      DeckCard(
          id: 101,
          stackId: 11,
          title: '补货',
          description: '',
          type: 'plain',
          order: 1,
          lastModified: 1,
          archived: false),
      DeckCard(
          id: 102,
          stackId: 11,
          title: '对账',
          description: '',
          type: 'plain',
          order: 2,
          lastModified: 1,
          archived: false),
    ]),
  ],
);

void main() {
  late Directory dir;
  late LocalStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-select');
    store = LocalStore(accountId: _account.id, root: dir);
  });

  tearDown(() async {
    await store.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  testWidgets('卡片菜单进多选，勾选后出现批量操作条，取消后退出', (tester) async {
    final c = ProviderContainer(overrides: [
      settingsProvider.overrideWith(
        (ref) async => const DeckSettings(
          accounts: [_account],
          activeAccountId: 'https://offline.example|ianzhi',
        ),
      ),
      localStoreProvider.overrideWithValue(store),
      boardProvider.overrideWith((ref) async* {
        yield _board;
      }),
      currentBoardIdProvider.overrideWith((ref) => 7),
    ]);
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: BoardView())),
    ));
    await tester.pump();

    expect(find.text('补货'), findsOneWidget);
    expect(find.text('已选 1 张'), findsNothing);

    // 第一张卡的菜单里点「多选」。
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('多选'));
    await tester.pumpAndSettle();

    expect(find.text('已选 1 张'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);

    // 多选模式下点另一张卡是勾选，不会跳详情。
    await tester.tap(find.text('对账'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 张'), findsOneWidget);

    await tester.tap(find.byTooltip('取消选择'));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 张'), findsNothing);
    expect(find.byIcon(Icons.check_circle), findsNothing);
  });
}
