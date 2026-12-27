// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'board_view.dart';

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
                      // 带 id 的 key：列按 id 认人，测试也能直接量列宽。
                      key: ValueKey('stack-${stack.id}'),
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


/// 一列：标题 + 卡片 + 内联添加。
class _StackColumn extends ConsumerStatefulWidget {
  const _StackColumn({
    super.key,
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
  Widget build(BuildContext context) =>
      PerfBuild.measure('board.column', () => _build(context));

  Widget _build(BuildContext context) {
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
