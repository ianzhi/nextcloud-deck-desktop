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
import 'package:flutter_nc_deck/src/ui/features/board/board_filters.dart';
import 'package:flutter_nc_deck/src/ui/features/board/board_menu.dart';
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

part 'board_view_parts/stacks.dart';
part 'board_view_parts/cards.dart';
part 'board_view_parts/chrome.dart';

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
              ref.invalidate(boardProvider);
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
            actions: [
              // 视图是「三选一」，不是「点一下换下一个」：放进菜单里点，
              // 用户才知道有哪些视图可选、现在是哪一个。
              BoardFilterButton(board: board, compact: true),
              const SizedBox(width: 4),
              const _ViewModeMenu(compact: true),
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
                TitleBarAction(
                  icon: Icons.sync,
                  tooltip: context.s.forceSync,
                  onTap: () {
                    ref.read(panelErrorProvider.notifier).state = null;
                    unawaited(
                        ref.read(syncControllerProvider.notifier).syncNow());
                  },
                ),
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
                  : Column(
                      children: [
                        Expanded(child: _StackRail(board: board)),
                        _ArchivedStacksBar(board: board),
                      ],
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
              : context.s.columnsAndCards(
                  stacks.length, board.activeCardCount),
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
                  unawaited(ref.read(syncControllerProvider.notifier).syncNow());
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

/// 横向的列区域。
///
/// 两件桌面端必须做对的事：列多了要能横向滚（普通鼠标滚轮也能滚），
/// 并且要有一条看得见的滚动条，否则用户不知道右边还有列。
