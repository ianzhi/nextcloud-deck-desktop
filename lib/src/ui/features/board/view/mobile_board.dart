// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'board_view.dart';

/// 手机端的看板主体。
///
/// 桌面是一排横着滚的列，每列里再竖着滚卡片——两个滚动方向叠在一屏里，
/// 单手上下滑很容易变成横向移动，而且一屏只能看见一列。
/// 手机换一种组织：列变成顶部一条横滑的 chip，正文只留**一列、全宽、单方向
/// 纵向**的卡片流。要换列点 chip，要新建点右下角那颗按钮。
class _MobileBoardBody extends ConsumerStatefulWidget {
  const _MobileBoardBody({super.key, required this.board});

  final DeckBoard board;

  @override
  ConsumerState<_MobileBoardBody> createState() => _MobileBoardBodyState();
}

class _MobileBoardBodyState extends ConsumerState<_MobileBoardBody> {
  /// 当前看的是哪一列。跟着 board 一起重建（外层用 board.id 当 key），
  /// 换看板就回到第一列，不会沿用上一块板的列序号。
  int _index = 0;
  final ScrollController _cards = ScrollController();

  @override
  void dispose() {
    _cards.dispose();
    super.dispose();
  }

  List<DeckStack> get _stacks => widget.board.activeStacks;

  Future<void> _compose(DeckStack stack) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MobileComposer(board: widget.board, stack: stack),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stacks = _stacks;
    if (stacks.isEmpty) {
      return EmptyHint(
        icon: Icons.view_column_outlined,
        title: context.s.noStacks,
        detail: context.s.noStacksHint,
        action: PrimaryButton(
          label: context.s.newStack,
          dense: true,
          onTap: () => newStackFlow(context, ref, widget.board),
        ),
      );
    }
    final index = _index.clamp(0, stacks.length - 1);
    final stack = stacks[index];

    return Stack(
      children: [
        Column(
          children: [
            _MobileStackChips(
              board: widget.board,
              stacks: stacks,
              index: index,
              onSelect: (next) {
                if (next == index) return;
                setState(() => _index = next);
                // 换列等同于换了一页内容：新列从顶部开始看。
                if (_cards.hasClients) _cards.jumpTo(0);
              },
              onNew: () => newStackFlow(context, ref, widget.board),
            ),
            Expanded(child: _cardStream(stack)),
          ],
        ),
        Positioned(
          right: DeckSpace.xxl,
          bottom: DeckSpace.xxl,
          child: _AddCardFab(
            onTap: () => _compose(stack),
            label: context.s.addCard,
          ),
        ),
      ],
    );
  }

  Widget _cardStream(DeckStack stack) {
    final filters = ref.watch(cardFiltersProvider);
    final unreadIds = unreadIdsFor(ref, widget.board, filters);
    final cards = filters.isEmpty
        ? stack.activeCards
        : stack.activeCards
            .where(filters.matcher(unreadCardIds: unreadIds))
            .toList();
    final account = ref.watch(activeAccountProvider);
    final participants =
        ref.watch(boardParticipantsProvider(widget.board.id)).valueOrNull ??
            const <DeckBoardParticipant>[];
    final names = {for (final p in participants) p.uid: p.displayName};

    if (cards.isEmpty) {
      if (stack.activeCards.isEmpty) {
        return EmptyHint(
          icon: Icons.inbox_outlined,
          title: context.s.noCards,
          action: PrimaryButton(
            label: context.s.addCard,
            dense: true,
            onTap: () => _compose(stack),
          ),
        );
      }
      // 有卡但被筛掉了：别让用户以为这列本来就是空的。
      return EmptyHint(
        icon: Icons.filter_alt_off_outlined,
        title: context.s.filterEmptyColumn,
        action: PrimaryButton(
          label: context.s.filterClearAll,
          dense: true,
          onTap: () => ref.read(cardFiltersProvider.notifier).state =
              const CardFilters(),
        ),
      );
    }

    return ListView.builder(
      controller: _cards,
      // 底部多留一截：最后一张卡不能被新建按钮压住。
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xl, DeckSpace.md, DeckSpace.xl, 84),
      itemCount: cards.length,
      itemBuilder: (context, i) {
        final card = cards[i];
        return GestureDetector(
          // 长按弹快捷操作：手机上最高频的几件事不必进详情页再退出来。
          onLongPress: () =>
              showMobileCardActions(context, ref, widget.board, card),
          child: _CardTile(
            board: widget.board,
            card: card,
            account: account,
            assigneeNames: names,
          ),
        );
      },
    );
  }
}

/// 顶部的列切换条：每列一颗 chip，带这张板的未完成张数。
class _MobileStackChips extends StatelessWidget {
  const _MobileStackChips({
    required this.board,
    required this.stacks,
    required this.index,
    required this.onSelect,
    required this.onNew,
  });

  final DeckBoard board;
  final List<DeckStack> stacks;
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 50,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(
            DeckSpace.xxl, DeckSpace.md, DeckSpace.xxl, DeckSpace.md),
        itemCount: stacks.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: DeckSpace.md),
        itemBuilder: (context, i) {
          if (i == stacks.length) {
            return _ChipShell(
              onTap: onNew,
              child: Icon(Icons.add, size: 16, color: DeckPalette.faint),
            );
          }
          final stack = stacks[i];
          final selected = i == index;
          return _ChipShell(
            selected: selected,
            onTap: () => onSelect(i),
            label: '${stack.title}  ${stack.activeCards.length}',
            // 筛选中时在 chip 上标出命中数，用户才知道「这列还有几张」。
            child: Text(
              stack.title,
              style: TextStyle(
                fontSize: DeckType.label,
                height: 1.1,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? Colors.white : DeckPalette.sub,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// chip 外壳：34 高、圆角 17，选中态是实心 accent。热区撑到 34+，够点。
class _ChipShell extends StatelessWidget {
  const _ChipShell({
    required this.onTap,
    required this.child,
    this.label,
    this.selected = false,
  });

  final VoidCallback onTap;
  final Widget child;
  final String? label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        mouseCursor: DeckCursor.click,
        borderRadius: DeckRadius.xlAll,
        onTap: onTap,
        child: Container(
          height: 34,
          constraints: const BoxConstraints(minWidth: 44),
          padding: const EdgeInsets.symmetric(horizontal: DeckSpace.xl),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? DeckPalette.accent : DeckPalette.pill,
            borderRadius: DeckRadius.xlAll,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// 右下角的新建按钮：胶囊形「+ 新建」，比圆形 FAB 更好点。
class _AddCardFab extends StatelessWidget {
  const _AddCardFab({required this.onTap, required this.label});

  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: DeckPalette.accent,
        borderRadius: BorderRadius.circular(23),
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: 0.5),
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: BorderRadius.circular(23),
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Padding(
              padding:
                  const EdgeInsets.fromLTRB(DeckSpace.xl, 0, DeckSpace.xxl, 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.add, size: 19, color: Colors.white),
                  const SizedBox(width: DeckSpace.sm),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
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

/// 从底部起一条输入框来新建卡片。
///
/// 手机上「先跳一页、填表、再回来」太重了：这里只有一行标题，回车就建一张，
/// 光标留在原地继续写下一张。到期/指派这些细活儿仍然点卡片进详情去做。
class _MobileComposer extends ConsumerStatefulWidget {
  const _MobileComposer({required this.board, required this.stack});

  final DeckBoard board;
  final DeckStack stack;

  @override
  ConsumerState<_MobileComposer> createState() => _MobileComposerState();
}

class _MobileComposerState extends ConsumerState<_MobileComposer> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;

  /// 已经连续建了几张：给一句「刚建好」的确认，不然一口气建五张时
  /// 用户会怀疑前四次到底有没有成功。
  int _created = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _controller.text.trim();
    if (title.isEmpty || _busy) return;
    setState(() => _busy = true);
    final ok =
        await ref.read(deckActionsProvider).createCard(widget.stack, title);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _created += 1;
        _controller.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: DeckPalette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          border: Border(top: BorderSide(color: DeckPalette.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                DeckSpace.xxl, DeckSpace.lg, DeckSpace.xxl, DeckSpace.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.s.addCard,
                        style: TextStyle(
                          fontSize: DeckType.title,
                          fontWeight: FontWeight.w600,
                          color: DeckPalette.text,
                        ),
                      ),
                    ),
                    Text(
                      widget.stack.title,
                      style: TextStyle(
                        fontSize: DeckType.caption,
                        color: DeckPalette.faint,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: DeckSpace.lg),
                DeckField(
                  controller: _controller,
                  autofocus: true,
                  hint: context.s.addCardHint,
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: DeckSpace.md),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _created == 0
                            ? context.s.addCardHint
                            : context.s.cardsCreated(_created),
                        style: TextStyle(
                          fontSize: DeckType.caption,
                          color: _created == 0
                              ? DeckPalette.faint
                              : DeckPalette.ok,
                        ),
                      ),
                    ),
                    DeckButton(
                      label: context.s.add,
                      dense: true,
                      busy: _busy,
                      onTap: _submit,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 长按卡片弹出的快捷操作层。
///
/// 完整编辑仍然在卡片详情页；这里只放手机上点开就想做完的几件事。
Future<void> showMobileCardActions(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  DeckCard card,
) async {
  final actions = ref.read(deckActionsProvider);
  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _CardActionSheet(board: board, card: card),
  );
  if (choice == null || !context.mounted) return;

  switch (choice) {
    case 'done':
      await actions.setCardDone(board, card, !card.isDone);
    case 'move':
      if (!context.mounted) return;
      final targetId = await _pickStack(context, board, card);
      if (targetId == null) return;
      final target = board.stackById(targetId);
      if (target != null) await actions.moveCard(board, card, target);
    case 'due':
      if (!context.mounted) return;
      final now = DateTime.now();
      final picked = await showDatePicker(
        context: context,
        initialDate: card.dueDate ?? now,
        firstDate: DateTime(now.year - 2),
        lastDate: DateTime(now.year + 5),
      );
      if (picked != null) {
        await actions.updateCard(board, card, dueDate: picked);
      }
    case 'clearDue':
      await actions.updateCard(board, card, clearDueDate: true);
    case 'archive':
      await actions.archiveCard(board, card);
    case 'delete':
      if (!context.mounted) return;
      final ok = await confirm(
        context,
        title: context.s.deleteCardTitle(card.title),
        detail: context.s.deleteCardDetail,
        danger: true,
      );
      if (ok) await actions.deleteCard(board, card);
    case 'edit':
      if (!context.mounted) return;
      await showCardDetail(context, board: board, card: card);
    case 'select':
      toggleCardSelection(ref, card.id);
  }
}

/// 选一列：点一下就走。
Future<int?> _pickStack(
  BuildContext context,
  DeckBoard board,
  DeckCard card,
) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _SheetShell(
      title: context.s.moveToStack(card.title),
      children: [
        for (final stack in board.activeStacks)
          _SheetRow(
            icon: Icons.view_column_outlined,
            label: stack.title,
            trailing: stack.id == card.stackId
                ? Icon(Icons.check, size: 17, color: DeckPalette.accent)
                : null,
            onTap: stack.id == card.stackId
                ? null
                : () => Navigator.of(sheetContext).pop(stack.id),
          ),
      ],
    ),
  );
}

/// 卡片操作层的骨壳：标题 + 卡片摘要 + 动作行。
class _CardActionSheet extends StatelessWidget {
  const _CardActionSheet({required this.board, required this.card});

  final DeckBoard board;
  final DeckCard card;

  @override
  Widget build(BuildContext context) {
    final stack = board.stackById(card.stackId);
    final facts = <String>[
      if (stack != null) stack.title,
      if (card.dueDate != null) _dueText(context, card.dueDate!),
      if (card.isDone) context.s.markDone,
    ];
    return _SheetShell(
      title: card.title.isEmpty ? context.s.untitled : card.title,
      subtitle: facts.isEmpty ? null : facts.join(' · '),
      children: [
        _SheetRow(
          icon: card.isDone ? Icons.undo : Icons.check,
          label: card.isDone ? context.s.markUndone : context.s.markDone,
          onTap: () => Navigator.of(context).pop('done'),
        ),
        _SheetRow(
          icon: Icons.arrow_forward,
          label: context.s.moveToAnotherStack,
          onTap: () => Navigator.of(context).pop('move'),
        ),
        _SheetRow(
          icon: Icons.schedule,
          label: context.s.dueField,
          onTap: () => Navigator.of(context).pop('due'),
        ),
        if (card.dueDate != null)
          _SheetRow(
            icon: Icons.event_busy,
            label: context.s.filterDueNone,
            onTap: () => Navigator.of(context).pop('clearDue'),
          ),
        _SheetRow(
          icon: Icons.edit_outlined,
          label: context.s.editCard,
          onTap: () => Navigator.of(context).pop('edit'),
        ),
        _SheetRow(
          icon: Icons.check_circle_outline,
          label: context.s.selectCards,
          onTap: () => Navigator.of(context).pop('select'),
        ),
        _SheetRow(
          icon: Icons.archive_outlined,
          label: context.s.archive,
          onTap: () => Navigator.of(context).pop('archive'),
        ),
        _SheetRow(
          icon: Icons.delete_outline,
          label: context.s.delete,
          danger: true,
          onTap: () => Navigator.of(context).pop('delete'),
        ),
      ],
    );
  }
}

/// 底部层的公共外壳：拖动条 + 标题 +（可选）副标题 + 内容。
class _SheetShell extends StatelessWidget {
  const _SheetShell({
    required this.title,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(top: BorderSide(color: DeckPalette.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(top: DeckSpace.md),
                decoration: BoxDecoration(
                  color: DeckPalette.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  DeckSpace.xxl, DeckSpace.xl, DeckSpace.xxl, DeckSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.title,
                      fontWeight: FontWeight.w600,
                      color: DeckPalette.text,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: DeckSpace.xs),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: DeckType.caption,
                        color: DeckPalette.faint,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const DeckHairline(),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: DeckSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: children,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 底部层里的一行：52 高，够拇指点。
class _SheetRow extends StatelessWidget {
  const _SheetRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? DeckPalette.danger : DeckPalette.text;
    return InkWell(
      mouseCursor: onTap == null ? null : DeckCursor.click,
      onTap: onTap,
      child: SizedBox(
        height: 52,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: DeckSpace.xxl),
          child: Row(
            children: [
              Icon(icon, size: 19, color: danger ? color : DeckPalette.sub),
              const SizedBox(width: DeckSpace.xl),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5, color: color),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

/// 点标题弹出的看板切换层。
///
/// 桌面从左侧栏切看板；手机上原来得从屏幕左边缘往右滑——单手够不着，
/// 还容易和系统的返回手势打架。改成点标题从底部弹。
Future<void> showBoardSwitcher(BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const _BoardSwitcherSheet(),
  );
  if (!context.mounted) return;
}

class _BoardSwitcherSheet extends ConsumerStatefulWidget {
  const _BoardSwitcherSheet();

  @override
  ConsumerState<_BoardSwitcherSheet> createState() =>
      _BoardSwitcherSheetState();
}

class _BoardSwitcherSheetState extends ConsumerState<_BoardSwitcherSheet> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final boards = ref.watch(boardsProvider).valueOrNull ?? const <DeckBoard>[];
    final current = ref.watch(currentBoardIdProvider);
    final q = _search.text.trim().toLowerCase();
    final shown = q.isEmpty
        ? boards
        : boards.where((b) => b.title.toLowerCase().contains(q)).toList();

    return _SheetShell(
      title: context.s.switchBoard,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
              DeckSpace.xxl, 0, DeckSpace.xxl, DeckSpace.md),
          child: DeckField(
            controller: _search,
            hint: context.s.searchBoards,
            dense: true,
            prefixIcon: Icons.search,
            onChanged: (_) => setState(() {}),
          ),
        ),
        for (final board in shown)
          _SheetRow(
            icon: Icons.view_kanban_outlined,
            label: board.title,
            trailing: board.id == current
                ? Icon(Icons.check, size: 17, color: DeckPalette.accent)
                : Text(
                    '${board.activeStacks.length} · ${board.activeCardCount}',
                    style: TextStyle(
                        fontSize: DeckType.caption, color: DeckPalette.faint),
                  ),
            onTap: board.id == current
                ? null
                : () async {
                    Navigator.of(context).pop();
                    await ref.read(deckActionsProvider).selectBoard(board.id);
                  },
          ),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.all(DeckSpace.xxl),
            child: Text(
              context.s.searchNoResults,
              style:
                  TextStyle(fontSize: DeckType.body, color: DeckPalette.faint),
            ),
          ),
        const DeckHairline(),
        _SheetRow(
          icon: Icons.add,
          label: context.s.newBoard,
          onTap: () async {
            Navigator.of(context).pop();
            await showNewBoardDialog(context);
          },
        ),
        _SheetRow(
          icon: Icons.delete_outline,
          label: context.s.boardTrash,
          onTap: () {
            Navigator.of(context).pop();
            ref.read(boardTrashMountedProvider.notifier).state = true;
            ref.read(panelViewProvider.notifier).state = PanelView.trash;
          },
        ),
      ],
    );
  }
}

/// 手机看板标题栏右侧的「⋯」：视图、筛选、同步、看板操作全收在这里。
///
/// 以前这排塞了筛选、视图、同步、看板菜单四个图标，每个热区都不到 44，
/// 拇指点下去经常点错隔壁。
class _MobileBoardOverflow extends ConsumerWidget {
  const _MobileBoardOverflow({required this.board});

  final DeckBoard board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(boardViewModeProvider);
    final filters = ref.watch(cardFiltersProvider);
    final syncing = ref.watch(syncControllerProvider.select((s) => s.syncing));

    return PopupMenuButton<String>(
      tooltip: context.s.boardMenu,
      color: DeckPalette.surfaceHi,
      onSelected: (value) async {
        if (value.startsWith('view:')) {
          final next = BoardViewMode.values.byName(value.substring(5));
          ref.read(boardViewModeProvider.notifier).state = next;
          return;
        }
        switch (value) {
          case 'filter':
            await showFilterSheet(context, board);
          case 'sync':
            ref.read(panelErrorProvider.notifier).state = null;
            await ref.read(syncControllerProvider.notifier).syncNow();
          default:
            await runBoardAction(
                context, ref, board, BoardAction.values.byName(value));
        }
      },
      itemBuilder: (context) => [
        for (final option in BoardViewMode.values)
          PopupMenuItem<String>(
            value: 'view:${option.name}',
            height: 38,
            child: Row(
              children: [
                Icon(
                  _modeIcon(option),
                  size: 16,
                  color: option == mode ? DeckPalette.accent : DeckPalette.sub,
                ),
                const SizedBox(width: DeckSpace.lg),
                Text(
                  _modeLabel(context, option),
                  style: TextStyle(
                    fontSize: DeckType.body,
                    fontWeight:
                        option == mode ? FontWeight.w600 : FontWeight.w400,
                    color:
                        option == mode ? DeckPalette.accent : DeckPalette.text,
                  ),
                ),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'filter',
          height: 38,
          child: Row(
            children: [
              Icon(
                Icons.filter_alt_outlined,
                size: 16,
                color: filters.isEmpty ? DeckPalette.sub : DeckPalette.accent,
              ),
              const SizedBox(width: DeckSpace.lg),
              Text(
                context.s.filterTitle,
                style:
                    TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
              ),
              if (!filters.isEmpty) ...[
                const SizedBox(width: DeckSpace.sm),
                Text(
                  '${filters.activeCount}',
                  style: TextStyle(
                    fontSize: DeckType.body,
                    fontWeight: FontWeight.w600,
                    color: DeckPalette.accent,
                  ),
                ),
              ],
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'sync',
          height: 38,
          enabled: !syncing,
          child: Row(
            children: [
              Icon(Icons.sync, size: 16, color: DeckPalette.sub),
              const SizedBox(width: DeckSpace.lg),
              Text(
                syncing ? context.s.syncing : context.s.forceSync,
                style:
                    TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        ...boardMenuEntries(context, board),
      ],
      icon: Icon(Icons.more_horiz, size: 22, color: DeckPalette.text),
    );
  }
}

/// 卡片操作层里的一行日期：就近的说「今天/明天」，其余用「月/日」。
String _dueText(BuildContext context, DateTime due) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(due.year, due.month, due.day);
  final diff = day.difference(today).inDays;
  if (diff == 0) return context.s.dueToday;
  if (diff == 1) return context.s.dueTomorrow;
  return '${due.month}/${due.day}';
}
