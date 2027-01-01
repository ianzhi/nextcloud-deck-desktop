// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/features/board/board_menu.dart';
import 'package:flutter_nc_deck/src/ui/features/board/sidebar.dart';
import 'package:flutter_nc_deck/src/ui/features/board/timeline_view.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'support/board_override.dart';

const _account = DeckAccount(
  id: 'https://a.example.com|bob',
  baseUrl: 'https://a.example.com',
  username: 'bob',
  appPassword: '',
);

final _board = DeckBoard(
  id: 7,
  title: '发布计划',
  color: '0082c9',
  stacks: [
    DeckStack(id: 21, title: '进行中', boardId: 7, order: 1, cards: [
      DeckCard(
        id: 201,
        stackId: 21,
        title: '写发布说明',
        description: '',
        type: 'plain',
        order: 1,
        lastModified: 1,
        archived: false,
        dueDate: DateTime(2026, 12, 30),
      ),
    ]),
  ],
);

DeckSettings _settings({bool collapsed = false}) => DeckSettings(
      accounts: const [_account],
      activeAccountId: _account.id,
      sidebarCollapsed: collapsed,
    );

Future<ProviderContainer> _container({
  DeckSettings? settings,
  Size size = const Size(1280, 800),
  WidgetTester? tester,
}) async {
  if (tester != null) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }
  final c = ProviderContainer(overrides: [
    settingsProvider.overrideWith((ref) async => settings ?? _settings()),
    boardsProvider.overrideWith((ref) => Stream.value([_board])),
    boardOverride(_board),
    selectedBoardIdProvider.overrideWith((ref) => 7),
  ]);
  addTearDown(c.dispose);
  await c.read(settingsProvider.future);
  return c;
}

void main() {
  testWidgets('桌面头部：视图是并列的三个选项，点哪个人就切哪个', (tester) async {
    final c = await _container(tester: tester);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: BoardView())),
    ));
    await tester.pumpAndSettle();

    // 三个视图同时在头部摆着，不是「点一下换下一个」的单个按钮。
    expect(find.text('看板'), findsWidgets);
    expect(find.text('到期'), findsOneWidget);
    expect(find.text('时间线'), findsOneWidget);

    await tester.tap(find.text('时间线'));
    await tester.pumpAndSettle();
    expect(c.read(boardViewModeProvider), BoardViewMode.timeline);
    expect(find.byType(TimelineView), findsOneWidget);

    await tester.tap(find.text('到期'));
    await tester.pumpAndSettle();
    expect(c.read(boardViewModeProvider), BoardViewMode.due);
  });

  testWidgets('桌面头部不再放搜索按钮：搜索是全局的，在侧栏', (tester) async {
    final c = await _container(tester: tester);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: BoardView())),
    ));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.search), findsNothing);
  });

  testWidgets('看板操作菜单：每条都有图标，文案不带省略号', (tester) async {
    late List<PopupMenuEntry<String>> entries;
    late List<BoardActionItem> items;
    final c = await _container(tester: tester);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        home: Scaffold(
          body: Builder(builder: (context) {
            entries = boardMenuEntries(context, _board);
            items = boardActionItems(context, _board);
            return const SizedBox.shrink();
          }),
        ),
      ),
    ));
    await tester.pump();

    // 每条菜单项都是「图标 + 文案」，文案里不再挂省略号。
    final rows = entries.whereType<PopupMenuItem<String>>().toList();
    for (final item in rows) {
      final row = item.child as Row;
      expect(row.children.first, isA<Icon>(), reason: '${item.value} 缺图标');
      // 结构是「图标 → 间距 → 文案」，文案外面裹一层 Flexible。
      final label = ((row.children.last as Flexible).child as Text).data;
      expect(label, isNotNull);
      expect(label, isNot(contains('…')), reason: '${item.value} 带省略号');
    }

    // 文案本身（i18n 源串）也都不带省略号。
    for (final item in items) {
      expect(item.label, isNot(contains('…')), reason: item.action.name);
    }

    // 归档与删除都在里面：侧栏列表右键菜单用的是同一份。
    final values = rows.map((i) => i.value).toList();
    expect(values, contains(BoardAction.archive.name));
    expect(values, contains(BoardAction.delete.name));
    expect(values.last, BoardAction.delete.name);
  });

  testWidgets('侧栏展开时顶部有全局搜索入口', (tester) async {
    final c = await _container(tester: tester);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: Row(children: [
        SizedBox(width: 236, child: Sidebar()),
      ]))),
    ));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.text('⌘F'), findsOneWidget);
    expect(find.byTooltip('收起侧栏'), findsOneWidget);
    // 展开态里能看到看板名字。
    expect(find.text('发布计划'), findsOneWidget);
  });

  testWidgets('侧栏底部的账号与设置在同一行', (tester) async {
    final c = await _container(tester: tester);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: Row(children: [
        SizedBox(width: 236, child: Sidebar()),
      ]))),
    ));
    await tester.pumpAndSettle();

    final name = tester.getRect(find.text('bob'));
    // 测试账号未存应用密码，按「退出保留」态在名称下显示「待重连」副标题；
    // 这里仍用名称下第二行来定位账号区底边，验证齿轮与它在同一行。
    final host = tester.getRect(find.text('待重连'));
    final gear = tester.getRect(find.byIcon(Icons.settings_outlined));

    // 同一行：齿轮的竖直线落在账号那一段（名字 + 主机名）的高度范围内，
    // 而不是掉到账号下面另起一行。
    expect(gear.center.dy, greaterThan(name.top));
    expect(gear.center.dy, lessThan(host.bottom));
    expect(gear.center.dx, greaterThan(name.center.dx));
    // 不再有独立的「设置」文字行。
    expect(find.text('设置'), findsNothing);
  });

  testWidgets('侧栏收起后只剩图标条，能再展开', (tester) async {
    final c = await _container(settings: _settings(collapsed: true), tester: tester);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: Scaffold(body: Row(children: [
        Sidebar(),
      ]))),
    ));
    await tester.pumpAndSettle();

    // 收起态：没有文字列表，只有色点和图标。
    expect(find.text('发布计划'), findsNothing);
    expect(find.byTooltip('展开侧栏'), findsOneWidget);
    expect(find.byTooltip('发布计划'), findsOneWidget);
    expect(find.text('⌘F'), findsNothing);
  });
}
