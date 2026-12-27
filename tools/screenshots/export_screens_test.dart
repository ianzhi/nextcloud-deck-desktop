// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// 生成 F-Droid 用的手机截图（1170×2532，3x）。
// 手机布局，数据是假数据，界面是真实界面；不用真机也不用模拟器。
//
//   ~/flutter/bin/flutter --no-version-check test tools/screenshots/export_screens_test.dart
//
// 产物落在 tools/screenshots/out/，再由 tools/screenshots/install.sh 拷进 fastlane。

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/my_day.dart';
import 'package:flutter_nc_deck/src/core/notification_inbox.dart';
import 'package:flutter_nc_deck/src/core/server_notifications.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/notification_inbox_state.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/board/due_view.dart';
import 'package:flutter_nc_deck/src/ui/features/board/timeline_view.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_nc_deck/src/ui/pages/me_view.dart';
import 'package:flutter_nc_deck/src/ui/pages/my_day_view.dart';
import 'package:flutter_nc_deck/src/ui/pages/notifications_view.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_tabs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:material_ui/material_ui.dart';

/// 预置一批通知：`state` 只有子类能碰，所以在这里继承一下，别在容器外面硬塞。
class _SeededInbox extends NotificationInbox {
  _SeededInbox(List<InboxEntry> entries)
      : super() {
    state = NotificationInboxState(entries: entries, loading: false);
  }
}

const _outDir = 'tools/screenshots/out';
const _fontPath = '/System/Library/Fonts/Supplemental/Arial Unicode.ttf';
const _iconFontPath =
    '/Users/ianzhi/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';

/// 截图里的假数据；中英文各一套，免得英文商店里挂着中文卡片。
class _Data {
  _Data(this.zh);

  final bool zh;

  String t(String cn, String en) => zh ? cn : en;

  DeckLabel label(int id, String cn, String en, String color) =>
      DeckLabel(id: id, title: t(cn, en), color: color);

  DeckBoard get board => DeckBoard(
        id: 1,
        title: t('产品发布', 'Release plan'),
        color: '0082c9',
        labels: [
          label(1, '发布', 'Release', '51b7ff'),
          label(2, '修复', 'Fix', 'ff9f43'),
          label(3, '文档', 'Docs', '9b59b6'),
        ],
        stacks: [
          DeckStack(
            id: 11,
            title: t('待办', 'To do'),
            boardId: 1,
            order: 1,
            cards: [
              DeckCard(
                id: 101,
                stackId: 11,
                title: t('整理 0.5 版本的发布说明', 'Write the 0.5 release notes'),
                description: t(
                  '按新功能 / 修复 / 工程分组，面向用户写清楚这一版变了什么。',
                  'Grouped by features, fixes and engineering, written for users.',
                ),
                type: 'plain',
                order: 1,
                lastModified: 1,
                archived: false,
                labels: [label(3, '文档', 'Docs', '9b59b6')],
                dueDate: DateTime.now().add(const Duration(hours: 3)),
                commentCount: 3,
                attachmentCount: 1,
              ),
              DeckCard(
                id: 102,
                stackId: 11,
                title: t('桌面端回收站只换右侧面板', 'Trash opens in the right pane'),
                description: '',
                type: 'plain',
                order: 2,
                lastModified: 1,
                archived: false,
                labels: [label(2, '修复', 'Fix', 'ff9f43')],
              ),
            ],
          ),
          DeckStack(
            id: 12,
            title: t('进行中', 'In progress'),
            boardId: 1,
            order: 2,
            cards: [
              DeckCard(
                id: 103,
                stackId: 12,
                title: t('F-Droid 上架：元数据与截图', 'F-Droid submission: metadata and screenshots'),
                description: t(
                  '补齐 fastlane 素材，提一个 merge request 给 fdroiddata。',
                  'Finish the fastlane assets and open a merge request to fdroiddata.',
                ),
                type: 'plain',
                order: 1,
                lastModified: 1,
                archived: false,
                labels: [label(1, '发布', 'Release', '51b7ff')],
                dueDate: DateTime.now().add(const Duration(days: 2)),
                commentCount: 5,
                attachmentCount: 2,
                assignedUsers: ['me'],
              ),
              DeckCard(
                id: 104,
                stackId: 12,
                title: t('手机上看板卡片的标题整段换行', 'Card titles wrap on phones'),
                description: '',
                type: 'plain',
                order: 2,
                lastModified: 1,
                archived: false,
                labels: [
                  label(2, '修复', 'Fix', 'ff9f43'),
                ],
              ),
            ],
          ),
          DeckStack(
            id: 13,
            title: t('已完成', 'Done'),
            boardId: 1,
            order: 3,
            cards: [
              DeckCard(
                id: 105,
                stackId: 13,
                title: t('通知设置统一到一个页面', 'Unified notification settings'),
                description: '',
                type: 'plain',
                order: 1,
                lastModified: 1,
                archived: false,
                done: DateTime.now(),
                labels: [label(1, '发布', 'Release', '51b7ff')],
              ),
            ],
          ),
        ],
      );

  MyDay get myDay {
    final b = board;
    MyDayItem item(DeckCard c) =>
        MyDayItem(board: b, stack: b.stacks.firstWhere((s) => s.id == c.stackId), card: c);
    return MyDay(
      overdue: [
        item(DeckCard(
          id: 201,
          stackId: 11,
          title: t('补上 F-Droid 的中文截图', 'Add the Chinese screenshots'),
          description: '',
          type: 'plain',
          order: 1,
          lastModified: 1,
          archived: false,
          labels: [label(1, '发布', 'Release', '51b7ff')],
          dueDate: DateTime.now().subtract(const Duration(days: 1)),
        )),
      ],
      today: [
        item(b.stacks.first.cards.first),
        item(b.stacks[1].cards.first),
      ],
      assigned: [
        item(DeckCard(
          id: 202,
          stackId: 11,
          title: t('看看上架微软商店要准备什么', 'Check what the Microsoft Store needs'),
          description: '',
          type: 'plain',
          order: 3,
          lastModified: 1,
          archived: false,
          assignedUsers: ['me'],
        )),
      ],
    );
  }

  List<InboxEntry> get notes {
    final now = DateTime.now();
    InboxEntry e(int id, String cn, String en, {bool read = false, DateTime? at}) =>
        InboxEntry(
          note: ServerNotification(
            id: id,
            app: 'deck',
            datetime: at ?? now,
            subject: t(cn, en),
            message: '',
            link: 'https://cloud.example.com/index.php/apps/deck/#/board/1/card/101',
          ),
          read: read,
        );
    return [
      e(1, '有人评论了你的卡片', 'Someone commented on your card'),
      e(2, '卡片「整理发布说明」今天到期', '“Write the release notes” is due today'),
      e(3, '看板「产品发布」建了一张新卡片', 'A new card was added to “Release plan”'),
      e(4, '卡片明天到期', 'A card is due tomorrow', read: true, at: now.subtract(const Duration(days: 1))),
      e(5, '你被指派了一张卡片', 'You were assigned a card', read: true, at: now.subtract(const Duration(days: 1))),
    ];
  }
}

final _theme = () {
  final base = buildDeckTheme(dark: false);
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
    primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Roboto'),
    tabBarTheme: base.tabBarTheme.copyWith(
      labelStyle: const TextStyle(fontFamily: 'Roboto'),
      unselectedLabelStyle: const TextStyle(fontFamily: 'Roboto'),
    ),
  );
}();

Future<void> _loadFont(String family, String path) async {
  final bytes = await File(path).readAsBytes();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)));
  await loader.load();
}

void main() {
  setUpAll(() async {
    Directory(_outDir).createSync(recursive: true);
    HttpOverrides.global = null;
    // 测试环境的默认字体族不止 Roboto 一个：Material 组件会按平台取
    // .SF UI Text / CupertinoSystemText 等，没注册就会退化成方框。
    for (final family in [
      'Roboto',
      'Ahem',
      'FlutterTest',
      '.SF UI Text',
      '.SF UI Display',
      'CupertinoSystemText',
      'CupertinoSystemDisplay',
      '.AppleSystemUIFont',
    ]) {
      await _loadFont(family, _fontPath);
    }
    await _loadFont('MaterialIcons', _iconFontPath);
  });

  for (final zh in [true, false]) {
    final data = _Data(zh);
    final locale = Locale(zh ? 'zh' : 'en');
    final prefix = zh ? 'zh' : 'en';

    Future<void> shoot(
      WidgetTester tester,
      String name,
      Widget body, {
      List<Override> extra = const [],
      void Function(ProviderContainer c)? setup,
    }) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final container = ProviderContainer(overrides: [
        boardProvider.overrideWith((ref) => AsyncValue.data(data.board)),
        boardsProvider.overrideWith((ref) => Stream.value([data.board])),
        settingsProvider.overrideWith((ref) async => const DeckSettings()),
        selectedBoardIdProvider.overrideWith((ref) => 1),
        ...extra,
      ]);
      addTearDown(container.dispose);
      setup?.call(container);

      final key = GlobalKey();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: DeckStringsScope(
            strings: DeckStrings.forLocale(locale),
            child: RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                locale: locale,
                localizationsDelegates: const [
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: const [Locale('zh'), Locale('en')],
                theme: _theme,
                home: body,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 3.0);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_outDir/${prefix}_$name.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    testWidgets('$prefix 看板', (tester) async {
      await shoot(
        tester,
        'board',
        const Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(child: BoardView()),
                DeckTabBar(),
              ],
            ),
          ),
        ),
      );
    });

    testWidgets('$prefix 我的一天', (tester) async {
      await shoot(
        tester,
        'myday',
        const Scaffold(body: SafeArea(child: MyDayView())),
        extra: [myDayProvider.overrideWith((ref) async => data.myDay)],
      );
    });

    testWidgets('$prefix 通知', (tester) async {
      await shoot(
        tester,
        'notifications',
        const Scaffold(body: SafeArea(child: NotificationsView())),
        extra: [
          notificationInboxProvider
              .overrideWith((ref) => _SeededInbox(data.notes)),
        ],
      );
    });

    testWidgets('$prefix 卡片详情', (tester) async {
      await shoot(
        tester,
        'card',
        CardDetailPage(board: data.board, card: data.board.stacks[1].cards.first),
      );
    });

    testWidgets('$prefix 到期', (tester) async {
      await shoot(
        tester,
        'due',
        Scaffold(body: SafeArea(child: DueView(board: data.board))),
      );
    });

    testWidgets('$prefix 我的', (tester) async {
      await shoot(
        tester,
        'me',
        const Scaffold(body: SafeArea(child: MeView())),
        extra: [
          activeAccountProvider.overrideWith((ref) => const DeckAccount(
                id: 'me@example.com|me',
                baseUrl: 'https://cloud.example.com',
                username: 'me',
                appPassword: '',
              )),
        ],
      );
    });

    testWidgets('$prefix 时间线', (tester) async {
      await shoot(
        tester,
        'timeline',
        Scaffold(
          body: SafeArea(child: TimelineView(board: data.board)),
        ),
      );
    });
  }
}
