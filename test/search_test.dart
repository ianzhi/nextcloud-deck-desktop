// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/sidebar.dart';
import 'package:flutter_nc_deck/src/ui/features/search/search_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _board = DeckBoard(
  id: 2,
  title: '亚马逊运营',
  stacks: [
    DeckStack(
      id: 21,
      title: '待办',
      boardId: 2,
      order: 1,
      cards: [
        DeckCard(
          id: 201,
          stackId: 21,
          title: '补货 FBA 第 4 批',
          description: '联系货代',
          type: 'plain',
          order: 1,
          lastModified: 0,
          archived: false,
        ),
        DeckCard(
          id: 202,
          stackId: 21,
          title: '已经不要的旧卡',
          description: '',
          type: 'plain',
          order: 2,
          lastModified: 0,
          archived: true,
        ),
      ],
    ),
  ],
);

const _archivedBoard = DeckBoard(
  id: 9,
  title: '去年的活动',
  archived: true,
  stacks: [],
);

void main() {
  late Directory dir;
  late LocalStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-search');
    store = LocalStore(accountId: 'search', root: dir);
    await store.writeBoard(_board);
    await store.writeBoards([_board, _archivedBoard]);
  });

  tearDown(() async {
    await store.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  testWidgets('搜索面板按看板分组列出命中，归档卡片不出现', (tester) async {
    final c = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: _SearchHarness()),
    ));

    await tester.tap(find.text('open'));
    // 输入框里有光标闪烁动画，pumpAndSettle 永远等不到静止，只能按帧数推进。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.enterText(find.byType(TextField), '补货');
    await tester.pump();
    // 防抖计时器走假时钟，真正的查询跑在 FFI 后台 isolate 里，要让真实时间过去。
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();

    expect(find.text('补货 FBA 第 4 批'), findsOneWidget);
    expect(find.text('亚马逊运营'), findsWidgets);

    await tester.enterText(find.byType(TextField), '旧卡');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump();
    // 归档的卡不该被搜出来。
    expect(find.text('已经不要的旧卡'), findsNothing);
  });

  testWidgets('侧栏把归档看板收进折叠区，展开后能点恢复', (tester) async {
    final c = ProviderContainer(overrides: [
      localStoreProvider.overrideWithValue(store),
      boardsProvider.overrideWith((ref) async* {
        yield [_board, _archivedBoard];
      }),
      currentBoardIdProvider.overrideWith((ref) => 2),
    ]);
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(
        home: Scaffold(body: Sidebar(width: 280)),
      ),
    ));
    await tester.pump();

    // 归档看板默认收起来，只留一个「已归档看板」入口。
    expect(find.text('去年的活动'), findsNothing);
    expect(find.text('已归档看板'), findsOneWidget);

    await tester.tap(find.text('已归档看板'));
    await tester.pump();

    expect(find.text('去年的活动'), findsOneWidget);
    expect(find.byIcon(Icons.unarchive_outlined), findsOneWidget);
  });
}

/// 只把搜索面板拉起来：`showCardSearch` 会等用户选中，这里不关心后续跳转。
class _SearchHarness extends ConsumerWidget {
  const _SearchHarness();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => showCardSearch(context, ref),
          child: const Text('open'),
        ),
      ),
    );
  }
}
