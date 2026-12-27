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
  Widget build(BuildContext context, WidgetRef ref) {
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
class _StackRail extends StatefulWidget {
  const _StackRail({required this.board});

  final DeckBoard board;

  @override
  State<_StackRail> createState() => _StackRailState();
}

class _StackRailState extends State<_StackRail> {
  final ScrollController _controller = ScrollController();

  /// 鼠标当前落在哪些列里。落在列里时竖向滚轮归列（滚卡片的纵向列表），
  /// 否则整列的卡片会被一起带着横滚，是桌面端最难忍受的那种「两个方向一起动」。
  final Set<int> _hovered = <int>{};

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 触控板横向滑动（dx）交给 ListView 自己处理，这里只管竖向滚轮。
  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (event.scrollDelta.dx != 0) return;
    if (_hovered.isNotEmpty) return;
    scrollBy(event.scrollDelta.dy);
  }

  void scrollBy(double delta) {
    if (delta == 0 || !_controller.hasClients) return;
    final position = _controller.position;
    final next = (position.pixels + delta)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (next != position.pixels) _controller.jumpTo(next);
  }

  void _setHovered(int stackId, bool inside) {
    if (inside) {
      _hovered.add(stackId);
    } else {
      _hovered.remove(stackId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stacks = widget.board.activeStacks;
    final touch = isTouchPlatform(context);
    final columnWidth = kanbanColumnWidth(context);
    return Listener(
      onPointerSignal: touch ? null : _onPointerSignal,
      child: Scrollbar(
        controller: _controller,
        // 触屏没有悬停态，常显的滚动条只会压住底部内容。
        thumbVisibility: !touch,
        scrollbarOrientation: ScrollbarOrientation.bottom,
        child: ListView.separated(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          // 底部留出滚动条的位置，避免最后一张卡片被压住。
          padding: EdgeInsets.fromLTRB(touch ? 10 : 26, touch ? 8 : 18,
              touch ? 10 : 26, touch ? 12 : 26),
          itemCount: stacks.length + 1,
          separatorBuilder: (_, __) => const SizedBox(width: 14),
          itemBuilder: (context, index) {
            if (index == stacks.length) {
              // 拖到「新建列」这块 = 放到最右边。
              return DragTarget<_DraggedStack>(
                onWillAcceptWithDetails: (_) => true,
                onAcceptWithDetails: (details) =>
                    _moveStack(stacks, details.data, stacks.length),
                builder: (context, candidates, _) => Row(
                  children: [
                    _InsertLine(visible: candidates.isNotEmpty),
                    _AddStackTile(board: widget.board, width: columnWidth),
                  ],
                ),
              );
            }
            final stack = stacks[index];
            return DragTarget<_DraggedStack>(
              onWillAcceptWithDetails: (_) => true,
              onAcceptWithDetails: (details) =>
                  _moveStack(stacks, details.data, index),
              builder: (context, candidates, _) => Row(
                children: [
                  _InsertLine(visible: candidates.isNotEmpty),
                  MouseRegion(
                    onEnter: (_) => _setHovered(stack.id, true),
                    onExit: (_) => _setHovered(stack.id, false),
                    child: _StackColumn(
                      board: widget.board,
                      stack: stack,
                      width: columnWidth,
                      railScrollBy: touch ? null : scrollBy,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// 把 [data] 这列拖到第 [index] 位。往前拖时先摘掉自己会让后面的位置前移一位。
  void _moveStack(List<DeckStack> stacks, _DraggedStack data, int index) {
    final from = stacks.indexWhere((s) => s.id == data.stack.id);
    if (from < 0) return;
    if (index > from) index -= 1;
    if (from == index) return;
    unawaited(
      ProviderScope.containerOf(context, listen: false)
          .read(deckActionsProvider)
          .moveStack(widget.board, data.stack, index),
    );
  }
}

/// 列间插入位置的提示线。
class _InsertLine extends StatelessWidget {
  const _InsertLine({required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: DeckDuration.fast,
      width: visible ? 3 : 0,
      height: 120,
      margin: EdgeInsets.only(right: visible ? 9 : 0, top: 6),
      decoration: BoxDecoration(
        color: visible ? DeckPalette.accent : Colors.transparent,
        borderRadius: DeckRadius.xsAll,
      ),
    );
  }
}

/// 顶部同步状态条：离线、待同步条数、上次同步时间。
///
/// 只在「缓存副本可能和服务端不一致」时才出来，平时不占地方。
class _SyncBar extends ConsumerWidget {
  const _SyncBar();

  static String _ago(DateTime time) {
    final diff = DateTime.now().difference(time);
    final s = DeckStrings.current;
    if (diff.inMinutes < 1) return s.justNow;
    if (diff.inMinutes < 60) return s.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return s.hoursAgo(diff.inHours);
    return s.daysAgo(diff.inDays);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    if (!sync.needsAttention && !sync.syncing) return const SizedBox.shrink();

    final last = sync.lastSyncedAt;
    final degraded = sync.offline || sync.serverDown;
    final banner = sync.banner(DeckStrings.current);
    final parts = <String>[
      if (sync.syncing) DeckStrings.current.syncing,
      if (banner != null) banner,
      if (last != null && !sync.syncing)
        DeckStrings.current.lastSync(_ago(last)),
      if (sync.pending > 0) DeckStrings.current.pendingSync(sync.pending),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 5, 8, 5),
      color: (degraded ? DeckPalette.warn : DeckPalette.sub)
          .withValues(alpha: 0.10),
      child: Row(
        children: [
          Icon(
            sync.offline
                ? Icons.cloud_off_outlined
                : degraded
                    ? Icons.dns_outlined
                    : Icons.sync_problem_outlined,
            size: 13,
            color: degraded ? DeckPalette.warn : DeckPalette.sub,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              parts.join(' · '),
              style:
                  TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
            ),
          ),
          if (sync.flushing || sync.syncing)
            const Padding(
              padding: EdgeInsets.only(right: 10),
              child: SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(strokeWidth: 1.5),
              ),
            )
          else
            DeckLinkButton(
              label: DeckStrings.current.syncNow,
              color: DeckPalette.sub,
              onTap: () =>
                  ref.read(syncControllerProvider.notifier).syncNow(),
            ),
        ],
      ),
    );
  }
}

class _BoardMenu extends ConsumerWidget {
  const _BoardMenu({required this.board});

  final DeckBoard board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: context.s.boardMenu,
      color: DeckPalette.surfaceHi,
      icon: Icon(Icons.more_horiz, size: 16, color: DeckPalette.sub),
      onSelected: (value) =>
          runBoardAction(context, ref, board, BoardAction.values.byName(value)),
      itemBuilder: (context) => boardMenuEntries(context, board),
    );
  }
}

/// 视图切换：三选一的菜单，不是「点一下换下一个」。
///
/// 宽屏用分段控件（三个选项一眼看全），窄屏用菜单（标题栏放不下三段文字）。
class _ViewModeMenu extends ConsumerWidget {
  const _ViewModeMenu({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(boardViewModeProvider);
    void pick(BoardViewMode next) {
      if (next == mode) return;
      ref.read(boardViewModeProvider.notifier).state = next;
    }

    if (compact) {
      return PopupMenuButton<BoardViewMode>(
        tooltip: context.s.viewLabel,
        color: DeckPalette.surfaceHi,
        padding: EdgeInsets.zero,
        onSelected: pick,
        icon: Icon(_modeIcon(mode), size: 18, color: DeckPalette.text),
        itemBuilder: (context) => [
          for (final option in BoardViewMode.values)
            PopupMenuItem<BoardViewMode>(
              value: option,
              height: 36,
              child: Row(
                children: [
                  Icon(_modeIcon(option),
                      size: 15,
                      color: option == mode
                          ? DeckPalette.accent
                          : DeckPalette.sub),
                  const SizedBox(width: 10),
                  Text(
                    _modeLabel(context, option),
                    style: TextStyle(
                      fontSize: DeckType.body,
                      color: option == mode
                          ? DeckPalette.accent
                          : DeckPalette.text,
                      fontWeight:
                          option == mode ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    return Tooltip(
      message: context.s.viewLabel,
      child: DeckSegmented<BoardViewMode>(
        values: BoardViewMode.values,
        value: mode,
        labelOf: _modeLabel,
        iconOf: _modeIcon,
        onChanged: pick,
        size: DeckSegSize.compact,
      ),
    );
  }
}

/// 头部工具区里的竖分隔线：把「视图切换」和「筛选 / 刷新」分组。
class _VLine extends StatelessWidget {
  const _VLine();

  @override
  Widget build(BuildContext context) {
    return const DeckHairline(vertical: true, indent: DeckSpace.xs);
  }
}

class _AddStackTile extends StatelessWidget {
  const _AddStackTile({required this.board, required this.width});

  final DeckBoard board;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width.clamp(180.0, 268.0),
      child: Align(
        alignment: Alignment.topCenter,
        child: Consumer(
          builder: (context, ref, _) => TextButton.icon(
            onPressed: () => newStackFlow(context, ref, board),
            icon: const Icon(Icons.add, size: 15),
            label: Text(context.s.newStack,
                style: const TextStyle(fontSize: DeckType.body)),
            style: TextButton.styleFrom(
              foregroundColor: DeckPalette.sub,
              backgroundColor: DeckPalette.surface.withValues(alpha: 0.5),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: DeckRadius.lgAll,
                side: BorderSide(color: DeckPalette.border),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 一列：标题 + 卡片 + 内联添加。
class _StackColumn extends ConsumerStatefulWidget {
  const _StackColumn({
    required this.board,
    required this.stack,
    required this.width,
    this.railScrollBy,
  });

  final DeckBoard board;
  final DeckStack stack;

  /// 列宽：桌面 268，手机随屏宽走（见 [kanbanColumnWidth]）。
  final double width;

  /// 卡片列表已经滚到底时，把剩下的竖向滚轮让给整列（横向滚列）。
  final void Function(double delta)? railScrollBy;

  @override
  ConsumerState<_StackColumn> createState() => _StackColumnState();
}

class _StackColumnState extends ConsumerState<_StackColumn> {
  /// 当前是不是在筛选。列头「命中 / 总数」和空列说明都看它。
  bool _filtersActive = false;

  bool _composing = false;
  bool _busy = false;
  bool _dragging = false;
  final TextEditingController _controller = TextEditingController();
  final FocusNode _composerFocus = FocusNode();
  final ScrollController _cardsController = ScrollController();
  final GlobalKey _columnKey = GlobalKey();
  final GlobalKey _listKey = GlobalKey();
  Size _size = const Size(268, 320);

  @override
  void initState() {
    super.initState();
    _composerFocus.addListener(() {
      // 点走、切到别的列、按 Esc 都会让这里失焦。输入框里没内容就收起，
      // 免得一列一直停在输入状态。
      if (!_composerFocus.hasFocus &&
          _composing &&
          _controller.text.trim().isEmpty) {
        setState(() => _composing = false);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _composerFocus.dispose();
    _cardsController.dispose();
    super.dispose();
  }

  /// 收起输入框。有内容时也收，并保留文本（用户再点「添加卡片」还能接着写）。
  void _cancelCompose() {
    _composerFocus.unfocus();
    if (_composing) setState(() => _composing = false);
  }

  /// 竖向滚轮：先滚卡片，滚到头再横移整列；落在卡片列表上时由 ListView 自己滚。
  void _onWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    // 触控板的横向滑动交给外层 ListView。
    if (dy == 0 || event.scrollDelta.dx != 0) return;

    final position =
        _cardsController.hasClients ? _cardsController.position : null;
    final canScroll = position != null &&
        position.maxScrollExtent > 0 &&
        (dy > 0
            ? position.pixels < position.maxScrollExtent - 0.5
            : position.pixels > 0.5);

    final listBox = _listKey.currentContext?.findRenderObject() as RenderBox?;
    final overList = listBox != null &&
        listBox.attached &&
        listBox.size.height > 0 &&
        (listBox.localToGlobal(Offset.zero) & listBox.size)
            .contains(event.position);

    if (overList) {
      // 指针在列表上：能滚就是 ListView 的活儿，别重复滚。
      if (!canScroll) widget.railScrollBy?.call(dy);
      return;
    }
    // 列头 / 空白 / 底栏：这里帮卡片滚一把，滚不动就把整列往旁边挪。
    if (canScroll) {
      _cardsController.jumpTo((position.pixels + dy)
          .clamp(position.minScrollExtent, position.maxScrollExtent));
      return;
    }
    widget.railScrollBy?.call(dy);
  }

  /// 让整列的虚影跟着光标走：锚点取光标相对整列左上角的位置。
  Offset _columnAnchor(
    Draggable<Object> draggable,
    BuildContext context,
    Offset position,
  ) {
    final box = _columnKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return const Offset(32, 22);
    return box.globalToLocal(position);
  }

  Future<void> _submit() async {
    final title = _controller.text.trim();
    if (title.isEmpty || _busy) return;
    setState(() => _busy = true);
    final ok =
        await ref.read(deckActionsProvider).createCard(widget.stack, title);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _controller.clear();
    }
  }

  /// [index] 是插到当前（不含被拖卡片）列表的第几个位置。
  Future<void> _dropCard(_DraggedCard data, int index) async {
    final card = data.card;
    // 同列内前后拖动时，源卡片先被摘掉会让后面的位置前移一位。
    if (card.stackId == widget.stack.id) {
      final current = widget.stack.activeCards;
      final from = current.indexWhere((c) => c.id == card.id);
      if (from >= 0 && index > from) index -= 1;
      if (from == index) return;
    }
    await ref.read(deckActionsProvider).moveCard(
          widget.board,
          card,
          widget.stack,
          index: index,
        );
  }

  /// 列头：标题 + 张数 + 菜单。它是列的拖动把手。
  Widget _header(List<DeckCard> cards) {
    // 筛选中时列头变成「命中 / 总数」：光显示命中数的话，用户看不出这列
    // 到底是被筛掉了几张，还是会以为这列本来就这么多。
    final total = widget.stack.activeCards.length;
    final filtering = cards.length != total || _filtersActive;
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 2, 0, 4),
      child: Row(
        children: [
          // 设计稿列头有个色点，但 Deck 的列没有颜色字段——按位置编颜色会
          // 被读成「状态色」（绿=完成），不如不画。
          Expanded(
            child: Text(
              widget.stack.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: DeckType.body,
                fontWeight: FontWeight.w600,
                color: DeckPalette.text,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: filtering
                  ? DeckPalette.accent.withValues(alpha: 0.12)
                  : DeckPalette.pill,
              borderRadius: DeckRadius.xlAll,
            ),
            child: RichText(
              text: TextSpan(
                style: const TextStyle(fontSize: DeckType.micro),
                children: filtering
                    ? [
                        TextSpan(
                          text: '${cards.length}',
                          style: TextStyle(
                            color: DeckPalette.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextSpan(
                          text: ' / $total',
                          style: TextStyle(color: DeckPalette.faint),
                        ),
                      ]
                    : [
                        TextSpan(
                          text: '$total',
                          style: TextStyle(color: DeckPalette.sub),
                        ),
                      ],
              ),
            ),
          ),
          const SizedBox(width: 2),
          _StackMenu(board: widget.board, stack: widget.stack),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(cardFiltersProvider);
    _filtersActive = !filters.isEmpty;
    final unreadIds = unreadIdsFor(ref, widget.board, filters);
    final cards = filters.isEmpty
        ? widget.stack.activeCards
        : widget.stack.activeCards
            .where(filters.matcher(unreadCardIds: unreadIds))
            .toList();
    return Listener(
      onPointerSignal: _onWheel,
      child: LayoutBuilder(
        builder: (context, constraints) {
          _size = constraints.biggest;
          return AnimatedOpacity(
            duration: DeckDuration.fast,
            opacity: _dragging ? 0.3 : 1,
            child: Container(
              key: _columnKey,
              width: widget.width,
              padding: const EdgeInsets.all(DeckSpace.md),
              decoration: BoxDecoration(
                // 暗色下是一层比页面亮一点的膜 + 细框，浅色下不画（设计稿里
                // 浅色列是裸的，白卡直接落在页面上）。
                color: DeckPalette.column,
                borderRadius: DeckRadius.lgAll,
                border: Border.all(color: DeckPalette.columnLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeaderDrag(cards),
                  _buildCards(cards),
                  _buildComposer(),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// 列头是拖动把手；拖起来时跟着走的虚影是整列，不是一个标题块。
  Widget _buildHeaderDrag(List<DeckCard> cards) {
    final data = _DraggedStack(board: widget.board, stack: widget.stack);
    final feedback =
        _ColumnGhost(stack: widget.stack, size: _size, width: widget.width);
    final child = _header(cards);
    final touch = isTouchPlatform(context);

    void started() => setState(() => _dragging = true);
    void ended() => setState(() => _dragging = false);

    // 触屏上普通 Draggable 会在按下的瞬间抢走手势，竖着滑一下就被理解成拖列；
    // 长按才拖符合手机上的拖拽习惯。鼠标端维持按下即拖。
    if (touch) {
      return LongPressDraggable<_DraggedStack>(
        data: data,
        dragAnchorStrategy: _columnAnchor,
        onDragStarted: started,
        onDragEnd: (_) => ended(),
        onDragCompleted: ended,
        onDraggableCanceled: (_, __) => ended(),
        feedback: feedback,
        child: child,
      );
    }
    return Draggable<_DraggedStack>(
      data: data,
      dragAnchorStrategy: _columnAnchor,
      onDragStarted: started,
      onDragEnd: (_) => ended(),
      onDragCompleted: ended,
      onDraggableCanceled: (_, __) => ended(),
      feedback: feedback,
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: child,
      ),
    );
  }

  Widget _buildCards(List<DeckCard> cards) {
    // 负责人头像需要在每张卡上显示 uid → 显示名的映射，这里按列取一次，
    // 免得每张卡各自去订阅一遍成员列表。
    final account = ref.watch(activeAccountProvider);
    final participants =
        ref.watch(boardParticipantsProvider(widget.board.id)).valueOrNull ??
            const <DeckBoardParticipant>[];
    final names = {for (final p in participants) p.uid: p.displayName};
    return Expanded(
      child: DragTarget<_DraggedCard>(
        // 整列都能接：落在列空白处 = 放到末尾。
        onWillAcceptWithDetails: (details) => true,
        onAcceptWithDetails: (details) => _dropCard(details.data, cards.length),
        builder: (context, candidates, rejected) => Container(
          decoration: BoxDecoration(
            color: candidates.isEmpty
                ? null
                : DeckPalette.accent.withValues(alpha: 0.06),
            borderRadius: DeckRadius.mdAll,
          ),
          child: cards.isEmpty && !_composing
              ? Center(
                  // 筛选把这一列筛空时必须说明原因：否则用户看到一列空白，
                  // 会以为卡片丢了 / 被删了，而不是「被我的条件挡掉了」。
                  child: _filtersActive && widget.stack.activeCards.isNotEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.filter_alt_outlined,
                                  size: 16, color: DeckPalette.faint),
                              const SizedBox(height: 6),
                              Text(
                                context.s.filterEmptyColumn,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: DeckType.caption,
                                  color: DeckPalette.faint,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        )
                      : Text(
                          context.s.noCards,
                          style: TextStyle(
                              fontSize: DeckType.caption,
                              color: DeckPalette.faint),
                        ),
                )
              : ListView.builder(
                  key: _listKey,
                  controller: _cardsController,
                  padding: EdgeInsets.zero,
                  itemCount: cards.length,
                  itemBuilder: (context, index) => _CardDropSlot(
                    index: index,
                    onDrop: (data) => _dropCard(data, index),
                    child: _DraggableCard(
                      board: widget.board,
                      card: cards[index],
                      account: account,
                      assigneeNames: names,
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildComposer() {
    return Padding(
      padding: const EdgeInsets.only(top: DeckSpace.sm),
      child: _composing
          // Esc 收起：内联输入框里回车是提交，退出只能靠 Esc / 关闭按钮 / 点别处。
          ? CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.escape):
                    _cancelCompose,
              },
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    // 单行输入：多行框里回车是插入换行，onSubmitted 不会触发，
                    // 所以这里必须是 maxLines: 1。
                    child: DeckField(
                      controller: _controller,
                      focusNode: _composerFocus,
                      autofocus: true,
                      dense: true,
                      hint: context.s.addCardHint,
                      onSubmitted: (_) => _submit(),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconBtn(
                    icon: Icons.check,
                    tooltip: context.s.add,
                    onTap: _busy ? null : _submit,
                  ),
                  IconBtn(
                    icon: Icons.close,
                    tooltip: context.s.collapseComposer,
                    onTap: _cancelCompose,
                  ),
                ],
              ),
            )
          // 虚线框 + 左对齐的「添加卡片」：虚线表示这里会长出新东西，
          // 实线容器会让人以为列底本来就有一块可编辑区域。
          : DeckDashedBox(
              height: 32,
              onTap: () {
                setState(() => _composing = true);
                _composerFocus.requestFocus();
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add, size: 14, color: DeckPalette.faint),
                  const SizedBox(width: DeckSpace.md),
                  Text(
                    context.s.addCard,
                    style: TextStyle(
                        fontSize: DeckType.body, color: DeckPalette.faint),
                  ),
                ],
              ),
            ),
    );
  }
}

/// 拖卡片时跟手的那层薄虚影：只要标题和色条，不接手势、不订阅 provider。
class _CardGhost extends StatelessWidget {
  const _CardGhost({required this.card});

  final DeckCard card;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Opacity(
        opacity: 0.92,
        child: Container(
          width: kanbanColumnWidth(context) - 16,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: DeckPalette.surfaceHi,
            borderRadius: DeckRadius.mdAll,
            boxShadow: DeckShadow.floating,
            border: card.uiColor == null
                ? null
                : Border(left: BorderSide(color: card.uiColor!, width: 3)),
          ),
          child: Text(
            card.title.isEmpty ? DeckStrings.current.untitled : card.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: DeckType.body,
              color: DeckPalette.text,
              decoration: card.isDone ? TextDecoration.lineThrough : null,
              decorationColor: DeckPalette.faint,
            ),
          ),
        ),
      ),
    );
  }
}

/// 拖列时跟着光标走的那层「整列虚影」：和真实列同尺寸，卡片压成灰色块。
class _ColumnGhost extends StatelessWidget {
  const _ColumnGhost({
    required this.stack,
    required this.size,
    required this.width,
  });

  final DeckStack stack;
  final Size size;
  final double width;

  @override
  Widget build(BuildContext context) {
    final cards = stack.activeCards;
    final height =
        size.height.isFinite && size.height > 80 ? size.height : 320.0;
    return Material(
      color: Colors.transparent,
      child: Opacity(
        opacity: 0.94,
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: DeckPalette.surface.withValues(alpha: 0.96),
            borderRadius: DeckRadius.lgAll,
            border: Border.all(color: DeckPalette.accent, width: 1.2),
            boxShadow: DeckShadow.floating,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 6),
                child: Row(
                  children: [
                    Icon(Icons.drag_indicator,
                        size: 14, color: DeckPalette.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        stack.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: DeckType.body,
                          fontWeight: FontWeight.w600,
                          color: DeckPalette.text,
                        ),
                      ),
                    ),
                    Text(
                      '${cards.length}',
                      style: TextStyle(
                          fontSize: DeckType.micro, color: DeckPalette.faint),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(DeckRadius.lg),
                  ),
                  child: ListView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    itemCount: cards.length,
                    itemBuilder: (context, index) {
                      final card = cards[index];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                        decoration: BoxDecoration(
                          color: DeckPalette.surfaceHi,
                          borderRadius: DeckRadius.smAll,
                        ),
                        child: Text(
                          card.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: DeckType.body,
                            color: DeckPalette.sub,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StackMenu extends ConsumerWidget {
  const _StackMenu({required this.board, required this.stack});

  final DeckBoard board;
  final DeckStack stack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: context.s.stackMenu,
      color: DeckPalette.surfaceHi,
      padding: EdgeInsets.zero,
      icon: Icon(Icons.more_horiz, size: 15, color: DeckPalette.faint),
      onSelected: (value) async {
        final actions = ref.read(deckActionsProvider);
        switch (value) {
          case 'rename':
            final name = await promptText(context,
                title: context.s.renameStack, initial: stack.title);
            if (name != null) await actions.renameStack(board, stack, name);
          case 'archive':
            final ok = await confirm(
              context,
              title: context.s.archiveStackTitle(stack.title),
              detail: context.s.archiveStackDetail,
            );
            if (ok) await actions.archiveStackCards(board, stack);
          case 'delete':
            final ok = await confirm(
              context,
              title: context.s.deleteStackTitle(stack.title),
              detail: context.s.deleteStackDetail,
              danger: true,
            );
            if (ok) await actions.deleteStack(board, stack);
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
            value: 'rename',
            height: 34,
            child: Text(context.s.renameStackEllipsis)),
        PopupMenuItem(
            value: 'archive',
            height: 34,
            child: Text(context.s.archiveStackCards)),
        const PopupMenuDivider(),
        PopupMenuItem(
            value: 'delete',
            height: 34,
            child: Text(context.s.deleteStackEllipsis)),
      ],
    );
  }
}

/// 卡片条目。
/// 首屏卡片的构建成本统计：一帧里所有卡片 build 的耗时加起来，帧后写一行。
///
/// 卡片是看板首屏最重的一块，但「一帧 379ms」到底是卡片自己贵、还是列壳/
/// 文字排版贵，只有把卡片那部分单独累加才分得清。
class _CardPerf {
  static int _us = 0;
  static int _count = 0;
  static bool _scheduled = false;

  static void card(int micros) {
    if (!Perf.enabled) return;
    _us += micros;
    _count++;
    if (_scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      Perf.write('board 卡片 $_count 张 build 累计 ${(_us / 1000).round()}ms');
      _us = 0;
      _count = 0;
      _scheduled = false;
    });
  }
}

class _CardTile extends ConsumerWidget {
  const _CardTile({
    required this.board,
    required this.card,
    required this.account,
    required this.assigneeNames,
  });

  final DeckBoard board;
  final DeckCard card;

  /// 当前账号：负责人头像要带 Basic 认证头去取服务端的 /avatar。
  final DeckAccount? account;

  /// uid → 显示名，来自看板成员列表；查不到的 uid 会退回用 uid 当名字。
  final Map<String, String> assigneeNames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sw = Perf.enabled ? (Stopwatch()..start()) : null;
    final built = _build(context, ref);
    if (sw != null) {
      sw.stop();
      _CardPerf.card(sw.elapsedMicroseconds);
    }
    return built;
  }

  Widget _build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(deckActionsProvider);
    // 只订阅「是否在多选」和「这张卡是否被选中」：否则勾掉一张卡，
    // 屏幕上所有卡片都会跟着重建一遍。
    final selection = ref.watch(selectedCardsProvider.select(
      (ids) => (empty: ids.isEmpty, mine: ids.contains(card.id)),
    ));
    // 有任意一张卡被选中就进入多选模式：点卡片改成勾选，不再直接打开详情。
    final selecting = !selection.empty;
    final selected = selection.mine;
    return Padding(
      padding: const EdgeInsets.only(bottom: DeckSpace.md),
      child: Material(
        // 卡片是白纸、列是浅底：反过来（灰卡片压在白列上）会让整列发脏。
        color: DeckPalette.surface,
        borderRadius: DeckRadius.mdAll,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.mdAll,
          onTap: selecting
              ? () => toggleCardSelection(ref, card.id)
              : () => showCardDetail(context, board: board, card: card),
          child: Container(
            // Deck 的卡片颜色：左侧一条竖色条，未设置就不画。
            decoration: BoxDecoration(
              borderRadius: DeckRadius.mdAll,
              boxShadow: [
                BoxShadow(
                  color: DeckPalette.tileShadow,
                  blurRadius: 2,
                  offset: const Offset(0, 1),
                ),
              ],
              border: Border(
                top: BorderSide(color: DeckPalette.border),
                right: BorderSide(color: DeckPalette.border),
                bottom: BorderSide(color: DeckPalette.border),
                left: card.uiColor == null
                    ? BorderSide(color: DeckPalette.border)
                    : BorderSide(color: card.uiColor!, width: 3),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (selecting)
                    Padding(
                      padding: const EdgeInsets.only(right: 4, top: 1),
                      child: Icon(
                        selected
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        size: 15,
                        color:
                            selected ? DeckPalette.accent : DeckPalette.faint,
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          card.title.isEmpty ? context.s.untitled : card.title,
                          style: TextStyle(
                            fontSize: DeckType.label,
                            height: 1.35,
                            color: card.isDone
                                ? DeckPalette.faint
                                : DeckPalette.text,
                            // 完成态和 Deck 网页端一致：标题划线 + 淡化。
                            decoration:
                                card.isDone ? TextDecoration.lineThrough : null,
                            decorationColor: DeckPalette.faint,
                          ),
                        ),
                        if (card.description.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            // 摘要不该看见 ** `- [ ]` 这些语法：先抹平成纯文字，
                            // 再压成一行（两行高只放得下能读的字）。
                            markdownToPlain(card.description),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: DeckType.caption,
                              color: card.isDone
                                  ? DeckPalette.faint.withValues(alpha: 0.65)
                                  : DeckPalette.faint,
                            ),
                          ),
                        ],
                        // 卡片底部只用一行：标签色条 + 到期/完成 + 计数在左，
                        // 负责人头像贴右。分两行时一张卡要占 5 行，一屏放不下三张。
                        if (card.isDone ||
                            card.labels.isNotEmpty ||
                            card.dueDate != null ||
                            card.commentCount > 0 ||
                            card.attachmentCount > 0 ||
                            card.commentsUnread > 0 ||
                            card.assignedUsers.isNotEmpty) ...[
                          const SizedBox(height: DeckSpace.md),
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (card.isDone) DoneChip(at: card.done),
                                    if (card.dueDate != null)
                                      DueChip(
                                          due: card.dueDate!,
                                          done: card.isDone),
                                    if (card.labels.isNotEmpty)
                                      LabelDots(labels: card.labels),
                                    if (card.commentCount > 0) ...[
                                      Icon(Icons.mode_comment_outlined,
                                          size: 11,
                                          color: card.commentsUnread > 0
                                              ? DeckPalette.accent
                                              : DeckPalette.faint),
                                      const SizedBox(width: 3),
                                      Text('${card.commentCount}',
                                          style: TextStyle(
                                              fontSize: DeckType.micro,
                                              color: card.commentsUnread > 0
                                                  ? DeckPalette.accent
                                                  : DeckPalette.faint)),
                                      if (card.commentsUnread > 0) ...[
                                        const SizedBox(width: 3),
                                        DeckTag(
                                            label: context.s
                                                .unreadCommentsBadge(
                                                    card.commentsUnread)),
                                      ],
                                    ],
                                    if (card.attachmentCount > 0) ...[
                                      Icon(Icons.attach_file,
                                          size: 11, color: DeckPalette.faint),
                                      const SizedBox(width: 3),
                                      Text('${card.attachmentCount}',
                                          style: TextStyle(
                                              fontSize: DeckType.micro,
                                              color: DeckPalette.faint)),
                                    ],
                                  ],
                                ),
                              ),
                              // 负责人头像贴右：一个人也显示，多人叠着排。
                              if (card.assignedUsers.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                AssigneeAvatarStack(
                                  account: account,
                                  size: 20,
                                  assignees: {
                                    for (final uid in card.assignedUsers)
                                      uid: assigneeNames[uid] ?? uid,
                                  },
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: context.s.cardMenu,
                    color: DeckPalette.surfaceHi,
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.more_vert,
                        size: 14, color: DeckPalette.faint),
                    onSelected: (value) async {
                      switch (value) {
                        case 'edit':
                          await showCardDetail(context,
                              board: board, card: card);
                        case 'done':
                          await actions.setCardDone(board, card, !card.isDone);
                        case 'select':
                          toggleCardSelection(ref, card.id);
                        case 'archive':
                          await actions.archiveCard(board, card);
                        case 'delete':
                          final ok = await confirm(
                            context,
                            title: context.s.deleteCardTitle(card.title),
                            detail: context.s.deleteCardDetail,
                            danger: true,
                          );
                          if (ok) await actions.deleteCard(board, card);
                        default:
                          if (value.startsWith('move:')) {
                            final stackId = int.parse(value.substring(5));
                            final target = board.stackById(stackId);
                            if (target != null) {
                              await actions.moveCard(board, card, target);
                            }
                          }
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                          value: 'edit',
                          height: 34,
                          child: Text(context.s.editCard)),
                      PopupMenuItem(
                        value: 'done',
                        height: 34,
                        child: Text(card.isDone
                            ? context.s.markUndone
                            : context.s.markDone),
                      ),
                      PopupMenuItem(
                          value: 'select',
                          height: 34,
                          child: Text(context.s.selectCards)),
                      for (final stack in board.activeStacks)
                        PopupMenuItem(
                          value: 'move:${stack.id}',
                          height: 34,
                          enabled: stack.id != card.stackId,
                          child: Text(context.s.moveToStack(stack.title)),
                        ),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                          value: 'archive',
                          height: 34,
                          child: Text(context.s.archive)),
                      PopupMenuItem(
                          value: 'delete',
                          height: 34,
                          child: Text(context.s.delete)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 拖拽时在 widget 之间传的负载：知道是从哪块看板拖出来的哪张卡。
class _DraggedCard {
  const _DraggedCard({required this.board, required this.card});

  final DeckBoard board;
  final DeckCard card;
}

/// 拖动一整列时的负载。
class _DraggedStack {
  const _DraggedStack({required this.board, required this.stack});

  final DeckBoard board;
  final DeckStack stack;
}

/// 可拖动的卡片磁贴。点击仍然是打开详情，按住拖动才是移动。
class _DraggableCard extends StatelessWidget {
  const _DraggableCard({
    required this.board,
    required this.card,
    required this.account,
    required this.assigneeNames,
  });

  final DeckBoard board;
  final DeckCard card;
  final DeckAccount? account;
  final Map<String, String> assigneeNames;

  @override
  Widget build(BuildContext context) {
    final tile = _CardTile(
      board: board,
      card: card,
      account: account,
      assigneeNames: assigneeNames,
    );
    final data = _DraggedCard(board: board, card: card);
    // 拖动时跟手的是整块磁贴的缩略版，不是系统截图，跨列时显示更干净。
    // 这里刻意不用完整 _CardTile：它是个 ConsumerWidget，每张卡都为虚影建一份
    // 就是白白多订阅一次 provider，卡片一多就是成百上千次。
    final feedback = _CardGhost(card: card);

    // 触屏：长按才拖。否则一次竖向滑动列表就被当成拖卡片，手机上一列永远滚不动。
    if (isTouchPlatform(context)) {
      return LongPressDraggable<_DraggedCard>(
        data: data,
        feedback: feedback,
        childWhenDragging: Opacity(opacity: 0.3, child: tile),
        child: tile,
      );
    }

    // 鼠标：用立即拖。ImmediateMultiDrag 在第一次移动就表态，比列表的
    // VerticalDrag（要过 18px slop 才认）先拿到手势，所以按住就能拖。
    return Draggable<_DraggedCard>(
      data: data,
      feedback: feedback,
      childWhenDragging: Opacity(opacity: 0.3, child: tile),
      child: MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: tile,
      ),
    );
  }
}

/// 卡片之间的落点槽：拖到这张卡的上沿就插在它前面，同时画一条提示线。
class _CardDropSlot extends StatefulWidget {
  const _CardDropSlot({
    required this.index,
    required this.onDrop,
    required this.child,
  });

  final int index;
  final ValueChanged<_DraggedCard> onDrop;
  final Widget child;

  @override
  State<_CardDropSlot> createState() => _CardDropSlotState();
}

class _CardDropSlotState extends State<_CardDropSlot> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    return DragTarget<_DraggedCard>(
      onWillAcceptWithDetails: (details) => true,
      onMove: (_) {
        if (!_hovering) setState(() => _hovering = true);
      },
      onLeave: (_) {
        if (_hovering) setState(() => _hovering = false);
      },
      onAcceptWithDetails: (details) {
        setState(() => _hovering = false);
        widget.onDrop(details.data);
      },
      builder: (context, candidates, rejected) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 提示线不加隐式动画：每张卡一个 AnimatedContainer 就是每张卡一个
          // AnimationController，21 张卡白白多 21 个；这条线只在拖动的一瞬间
          // 出现，硬切没人看得出来。
          SizedBox(
            height: _hovering ? 8 : 0,
            child: _hovering
                ? Container(
                    height: 3,
                    decoration: BoxDecoration(
                      color: DeckPalette.accent,
                      borderRadius: DeckRadius.xsAll,
                    ),
                  )
                : null,
          ),
          widget.child,
        ],
      ),
    );
  }
}

/// 已归档列：归档后这一列整列从看板上消失（卡片都还在），收在底部一条里
/// 恢复。没有归档列时整条不出现。
class _ArchivedStacksBar extends ConsumerStatefulWidget {
  const _ArchivedStacksBar({required this.board});

  final DeckBoard board;

  @override
  ConsumerState<_ArchivedStacksBar> createState() => _ArchivedStacksBarState();
}

class _ArchivedStacksBarState extends ConsumerState<_ArchivedStacksBar> {
  bool _expanded = false;
  int? _busy;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(archivedStacksProvider(widget.board.id));
    final stacks = async.valueOrNull ?? const <DeckStack>[];
    if (stacks.isEmpty && !async.isLoading) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        border: Border(top: BorderSide(color: DeckPalette.border)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            mouseCursor: DeckCursor.click,
            borderRadius: DeckRadius.smAll,
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.archive_outlined,
                      size: 13, color: DeckPalette.faint),
                  const SizedBox(width: 6),
                  Text(
                    stacks.isEmpty
                        ? context.s.loading
                        : context.s.archivedStacksHeader(stacks.length),
                    style: TextStyle(
                        fontSize: DeckType.caption, color: DeckPalette.sub),
                  ),
                  const Spacer(),
                  Icon(
                    _expanded ? Icons.expand_more : Icons.expand_less,
                    size: 16,
                    color: DeckPalette.faint,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Text(context.s.archivedStacksHint,
                style: TextStyle(
                    fontSize: DeckType.micro, color: DeckPalette.faint)),
            const SizedBox(height: 4),
            for (final stack in stacks)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      stack.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: DeckType.body, color: DeckPalette.sub),
                    ),
                  ),
                  Text(
                    context.s.archivedStackCards(stack.cards.length),
                    style: TextStyle(
                        fontSize: DeckType.micro, color: DeckPalette.faint),
                  ),
                  const SizedBox(width: 6),
                  DeckLinkButton(
                    label: context.s.restore,
                    busy: _busy == stack.id,
                    onTap: _busy == stack.id
                        ? null
                        : () async {
                            setState(() => _busy = stack.id);
                            await ref
                                .read(deckActionsProvider)
                                .restoreStack(widget.board, stack);
                            if (!mounted) return;
                            setState(() => _busy = null);
                          },
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// 已归档卡片面板：归档掉的卡在列里看不见，但服务器上还在，得有个地方恢复。
Future<void> showArchivedCards(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
) async {
  await showDeckDialog<void>(
    context: context,
    builder: (context) => _ArchivedCardsDialog(boardId: board.id),
  );
}

class _ArchivedCardsDialog extends ConsumerWidget {
  const _ArchivedCardsDialog({required this.boardId});

  final int boardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(boardProvider).valueOrNull;
    final stacks = board?.stacks ?? const <DeckStack>[];
    final groups = <DeckStack, List<DeckCard>>{
      for (final stack in stacks)
        if (stack.cards.any((c) => c.archived))
          stack: stack.cards.where((c) => c.archived).toList(),
    };

    return DeckDialog(
      title: context.s.archivedCards,
      icon: Icons.inventory_2_outlined,
      width: DeckDialogWidth.md,
      onClose: () => Navigator.of(context).pop(),
      flushContent: true,
      contentPadding: const EdgeInsets.symmetric(vertical: DeckSpace.md),
      child: groups.isEmpty
            ? Text(
                context.s.archivedCardsEmpty,
                style:
                    TextStyle(fontSize: DeckType.body, color: DeckPalette.sub),
              )
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final entry in groups.entries) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 4),
                        child: Text(
                          entry.key.title,
                          style: TextStyle(
                            fontSize: DeckType.caption,
                            color: DeckPalette.faint,
                          ),
                        ),
                      ),
                      for (final card in entry.value)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                card.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: DeckType.body,
                                  color: DeckPalette.sub,
                                ),
                              ),
                            ),
                            DeckLinkButton(
                              label: context.s.restore,
                              onTap: board == null
                                  ? null
                                  : () => ref
                                      .read(deckActionsProvider)
                                      .archiveCard(board, card,
                                          archived: false),
                            ),
                          ],
                        ),
                    ],
                  ],
                ),
              ),
      actions: [
        DeckButton(
          label: context.s.close,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// 切换一张卡的选中态。全部取消后自然退出多选模式。
void toggleCardSelection(WidgetRef ref, int cardId) {
  final next = {...ref.read(selectedCardsProvider)};
  if (!next.remove(cardId)) next.add(cardId);
  ref.read(selectedCardsProvider.notifier).state = next;
}

/// 多选模式下的底部操作条：归档 / 删除选中的卡片。
class _SelectionBar extends ConsumerWidget {
  const _SelectionBar({required this.board});

  final DeckBoard board;

  List<DeckCard> _selectedOf(WidgetRef ref) {
    final ids = ref.watch(selectedCardsProvider);
    return [
      for (final stack in board.stacks)
        for (final card in stack.cards)
          if (ids.contains(card.id)) card,
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = _selectedOf(ref);
    final actions = ref.read(deckActionsProvider);

    return Container(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        border: Border(top: BorderSide(color: DeckPalette.border)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      child: Row(
        children: [
          Text(
            context.s.selectedCount(cards.length),
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
          ),
          const Spacer(),
          DeckLinkButton(
            label: context.s.archiveSelected,
            dense: false,
            color: DeckPalette.text,
            onTap: () async {
              // 一张一张发：批量接口 Deck 没有，逐条走同一套本地应用 + 排队逻辑
              // 反而不会因为中间失败整批回滚。
              for (final card in cards) {
                await actions.archiveCard(board, card);
              }
              ref.read(selectedCardsProvider.notifier).state = const {};
            },
          ),
          DeckLinkButton(
            label: context.s.deleteSelected,
            dense: false,
            color: DeckPalette.danger,
            onTap: () async {
              final ok = await confirm(
                context,
                title: context.s.selectedCount(cards.length),
                detail: context.s.deleteCardDetail,
                danger: true,
              );
              if (!ok) return;
              for (final card in cards) {
                await actions.deleteCard(board, card);
              }
              ref.read(selectedCardsProvider.notifier).state = const {};
            },
          ),
          const SizedBox(width: 2),
          IconBtn(
            icon: Icons.close,
            tooltip: context.s.clearSelection,
            onTap: () =>
                ref.read(selectedCardsProvider.notifier).state = const {},
          ),
        ],
      ),
    );
  }
}

IconData _modeIcon(BoardViewMode mode) {
  switch (mode) {
    case BoardViewMode.columns:
      return Icons.view_column_outlined;
    case BoardViewMode.due:
      return Icons.event_note_outlined;
    case BoardViewMode.timeline:
      return Icons.timeline_outlined;
  }
}

String _modeLabel(BuildContext context, BoardViewMode mode) {
  switch (mode) {
    case BoardViewMode.columns:
      return context.s.viewColumns;
    case BoardViewMode.due:
      return context.s.viewDue;
    case BoardViewMode.timeline:
      return context.s.viewTimeline;
  }
}
