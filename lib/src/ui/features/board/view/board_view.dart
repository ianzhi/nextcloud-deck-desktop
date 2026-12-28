// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/core/perf.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/state/card_filters.dart';
import 'package:flutter_nc_deck/src/ui/features/board/board_filters.dart';
import 'package:flutter_nc_deck/src/ui/features/board/board_menu.dart';
import 'package:flutter_nc_deck/src/ui/features/board/new_board_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/search/search_sheet.dart';
import 'package:flutter_nc_deck/src/ui/features/board/due_view.dart';
import 'package:flutter_nc_deck/src/ui/features/board/timeline_view.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/avatar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/perf_page.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_nc_deck/src/core/markdown_text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

part 'stacks.dart';
part 'cards.dart';
part 'chrome.dart';
part 'mobile_board.dart';

/// 看板主体：一列列 Stack，列里是卡片。
class BoardView extends ConsumerWidget {
  const BoardView({super.key});

  /// 没有看板可显示时的骨架：手机上仍然要有一条标题栏，不然只剩一片空白，
  /// 连唤出看板抽屉的按钮都没有了。
  Widget _scaffoldEmpty(BuildContext context, WidgetRef ref, Widget body) {
    if (!isCompactWidth(context)) return body;
    return Column(
      children: [
        MobileTitleBar(
          title: context.s.boards,
          leading: TitleBarAction(
            icon: Icons.menu,
            tooltip: context.s.boards,
            color: DeckPalette.text,
            onTap: () => ref.read(sidebarDrawerProvider.notifier).state =
                !ref.read(sidebarDrawerProvider),
          ),
        ),
        Expanded(child: body),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boardId = ref.watch(currentBoardIdProvider);
    if (boardId == null) {
      return _scaffoldEmpty(
        context,
        ref,
        EmptyHint(
          icon: Icons.dashboard_customize_outlined,
          title: context.s.selectBoard,
          detail: context.s.selectBoardHint,
          action: PrimaryButton(
            label: context.s.boards,
            dense: true,
            onTap: () => ref.read(sidebarDrawerProvider.notifier).state = true,
          ),
        ),
      );
    }

    // 看板页打开着就等于「我在看这块板」，离开时 provider 销毁、会话注销。
    ref.watch(boardSessionProvider);
    final boardAsync = ref.watch(boardProvider);
    return boardAsync.when(
      // 重新拉同一块看板时保留旧数据，否则列和卡片会先被 loading 清空再出现。
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => _scaffoldEmpty(
        context,
        ref,
        const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (e, _) => _scaffoldEmpty(
        context,
        ref,
        EmptyHint(
          icon: Icons.cloud_off_outlined,
          title: context.s.boardLoadFailed,
          detail: '$e',
          action: PrimaryButton(
            label: context.s.retry,
            dense: true,
            onTap: () {
              ref.read(panelErrorProvider.notifier).state = null;
              ref.invalidate(boardRemoteProvider);
            },
          ),
        ),
      ),
      data: (board) {
        if (board == null) {
          return _scaffoldEmpty(
            context,
            ref,
            EmptyHint(
              icon: Icons.dashboard_customize_outlined,
              title: context.s.selectBoard,
            ),
          );
        }
        // 数据到位这一笔单独记：慢在界面还是慢在网络，看这条日志就分得清。
        return PerfDataReady(
          name: 'board',
          id: board.id,
          detail: '${board.activeStacks.length} 列 / '
              '${board.activeStacks.fold<int>(0, (n, s) => n + s.cards.length)} 卡',
          child: _BoardBody(board: board),
        );
      },
    );
  }
}

class _BoardBody extends ConsumerWidget {
  const _BoardBody({required this.board});

  final DeckBoard board;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      PerfBuild.measure('board.body', () => _build(context, ref));

  Widget _build(BuildContext context, WidgetRef ref) {
    final stacks = board.activeStacks;
    final selectedCards = ref.watch(selectedCardsProvider);

    final compact = isCompactWidth(context);
    if (compact) {
      // 手机上这条头就是标题栏：自带状态栏 inset 与底色，滚动内容从它下面过。
      //
      // 顶部这排只留三样东西：抽屉、搜索、溢出菜单。以前这里挤着筛选、视图、
      // 同步、看板菜单四个图标，每个热区都不到 44，拇指点下去经常点错隔壁；
      // 现在视图/筛选/同步/看板操作全收进「⋯」里，标题本身点开是切看板。
      final mode = ref.watch(boardViewModeProvider);
      final syncing =
          ref.watch(syncControllerProvider.select((s) => s.syncing));
      return Column(
        children: [
          MobileTitleBar(
            title: board.title,
            accent: board.uiColor,
            leading: TitleBarAction(
              icon: Icons.menu,
              tooltip: context.s.boards,
              color: DeckPalette.text,
              onTap: () => ref.read(sidebarDrawerProvider.notifier).state =
                  !ref.read(sidebarDrawerProvider),
            ),
            // 点标题 = 切看板：从底部弹一层，不再非要够到屏幕左边缘往右滑。
            onTitleTap: () => showBoardSwitcher(context, ref),
            actions: [
              TitleBarAction(
                icon: Icons.search,
                tooltip: context.s.searchTitle,
                onTap: () => showCardSearch(context, ref),
              ),
              if (syncing)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 2),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              _MobileBoardOverflow(board: board),
            ],
          ),
          const _SyncBar(),
          if (mode != BoardViewMode.due) ActiveFilterBar(board: board),
          Expanded(
            child: switch (mode) {
              BoardViewMode.due => DueView(board: board),
              BoardViewMode.timeline => TimelineView(board: board),
              // 列视图在手机上换成「列 chip + 单列纵向流」，见 mobile_board.dart。
              // key 带 board.id：换看板就重置回第一列，不沿用上一块板的列序号。
              BoardViewMode.columns => _MobileBoardBody(
                  key: ValueKey('mobile-board-${board.id}'),
                  board: board,
                ),
            },
          ),
          if (selectedCards.isNotEmpty) _SelectionBar(board: board),
        ],
      );
    }

    return Column(
      children: [
        DeckPageHeader(
          // 窄屏还是得先给一个抽屉入口，宽屏上这一整块就只有看板色点。
          leading: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (MediaQuery.sizeOf(context).width < 720) ...[
                IconBtn(
                  icon: Icons.menu,
                  tooltip: context.s.boards,
                  onTap: () => ref.read(sidebarDrawerProvider.notifier).state =
                      !ref.read(sidebarDrawerProvider),
                ),
                const SizedBox(width: 6),
              ],
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: board.uiColor,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          title: board.title,
          subtitle: board.archived
              ? '${context.s.archived} · '
                  '${context.s.columnsAndCards(stacks.length, board.activeCardCount)}'
              : context.s.columnsAndCards(stacks.length, board.activeCardCount),
          // 右侧这一组是看板自己的操作，整组贴右：视图 / 同步 / 看板菜单。
          // 搜索不属于看板，它是全局的，放在侧栏顶部（⌘F 也能直接叫出来），
          // 跟这些操作挤在一排只会让人以为「搜索只搜这块看板」。
          actions: [
            const _ViewModeMenu(compact: false),
            const _VLine(),
            BoardFilterButton(board: board),
            if (ref.watch(syncControllerProvider.select((s) => s.syncing)))
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 5),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              IconBtn(
                icon: Icons.sync,
                tooltip: context.s.forceSync,
                onTap: () {
                  ref.read(panelErrorProvider.notifier).state = null;
                  unawaited(
                      ref.read(syncControllerProvider.notifier).syncNow());
                },
              ),
            const _VLine(),
            _BoardMenu(board: board),
          ],
        ),
        const _SyncBar(),
        if (ref.watch(boardViewModeProvider) != BoardViewMode.due)
          ActiveFilterBar(board: board),
        Expanded(
          child: switch (ref.watch(boardViewModeProvider)) {
            BoardViewMode.due => DueView(board: board),
            BoardViewMode.timeline => TimelineView(board: board),
            BoardViewMode.columns => stacks.isEmpty
                ? EmptyHint(
                    icon: Icons.view_column_outlined,
                    title: context.s.noStacks,
                    detail: context.s.noStacksHint,
                    action: PrimaryButton(
                      label: context.s.newStack,
                      dense: true,
                      onTap: () => newStackFlow(context, ref, board),
                    ),
                  )
                : _StackRail(board: board),
          },
        ),
        if (selectedCards.isNotEmpty) _SelectionBar(board: board),
      ],
    );
  }
}
