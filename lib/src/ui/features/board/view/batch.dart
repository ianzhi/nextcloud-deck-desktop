// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'board_view.dart';

/// 批量选择 / 批量操作的界面与编排。
///
/// 执行层不另起炉灶：每张卡都走既有的 [DeckActions]（内部落本地库、入离线
/// 队列、触发日历同步），这里只负责多选集合、弹窗、顺序执行、进度与失败重试。

typedef BatchCardOp = Future<BatchItemOutcome> Function(DeckCard card);

/// 当前看板里可参与批量操作的卡片（未归档、按列与 order 排平）。
List<DeckCard> selectableBoardCards(DeckBoard board) {
  return [
    for (final stack in board.activeStacks) ...stack.activeCards,
  ]..sort((a, b) {
      final byStack = a.stackId.compareTo(b.stackId);
      if (byStack != 0) return byStack;
      return a.order.compareTo(b.order);
    });
}

/// 这些选中 id 对应的、仍在当前看板的卡片（保持看板顺序）。
List<DeckCard> selectedBoardCards(DeckBoard board, Set<int> ids) {
  if (ids.isEmpty) return const [];
  return [
    for (final card in selectableBoardCards(board))
      if (ids.contains(card.id)) card,
  ];
}

/// 扁平后的卡片 id 顺序，供 Shift 区间选择。
List<int> selectableCardIds(DeckBoard board) =>
    selectableBoardCards(board).map((c) => c.id).toList();

void clearSelection(WidgetRef ref) {
  ref.read(selectedCardsProvider.notifier).state = const {};
  ref.read(selectionAnchorProvider.notifier).state = null;
}

void selectAllBoardCards(WidgetRef ref, DeckBoard board) {
  final ids = selectableCardIds(board).toSet();
  if (ids.isEmpty) return;
  ref.read(selectedCardsProvider.notifier).state = ids;
  ref.read(selectionAnchorProvider.notifier).state = ids.first;
}

/// 卡片点击的统一入口：
/// - 普通点击且当前没有多选 → 打开详情；
/// - 多选模式下普通点击 / ⌘(Ctrl)+点击 → 勾选切换；
/// - Shift+点击 → 从锚点连选。
void handleCardTap(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  DeckCard card,
) {
  final keyboard = HardwareKeyboard.instance;
  final additive = keyboard.isMetaPressed || keyboard.isControlPressed;
  final range = keyboard.isShiftPressed;
  final ids = ref.read(selectedCardsProvider);

  if (range) {
    final anchor = ref.read(selectionAnchorProvider) ?? card.id;
    final next = shiftIdRangeSelection(
      orderedIds: selectableCardIds(board),
      anchorId: anchor,
      targetId: card.id,
      current: ids,
    );
    ref.read(selectedCardsProvider.notifier).state = next;
    ref.read(selectionAnchorProvider.notifier).state = anchor;
    return;
  }

  if (additive || ids.isNotEmpty) {
    toggleCardSelection(ref, card.id);
    ref.read(selectionAnchorProvider.notifier).state = card.id;
    return;
  }

  showCardDetail(context, board: board, card: card);
}

// ===========================================================================
// 顶部选择计数栏
// ===========================================================================

/// 多选时替换普通看板标题栏：退出、已选数量、全选，以及桌面端按键提示。
class SelectionTopBar extends ConsumerWidget {
  const SelectionTopBar({super.key, required this.board, required this.compact});

  final DeckBoard board;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = selectedBoardCards(board, ref.watch(selectedCardsProvider))
        .length;
    final strings = context.s;

    if (compact) {
      return MobileTitleBar(
        title: strings.selectedCount(count),
        leading: TitleBarAction(
          icon: Icons.close,
          tooltip: strings.clearSelection,
          color: DeckPalette.text,
          onTap: () => clearSelection(ref),
        ),
        actions: [
          TitleBarAction(
            icon: Icons.select_all,
            tooltip: strings.selectAllBoard,
            onTap: () => selectAllBoardCards(ref, board),
          ),
        ],
      );
    }

    final isMac = Theme.of(context).platform == TargetPlatform.macOS;
    final modifier = isMac ? '⌘' : 'Ctrl';

    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: DeckSpace.lg),
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        border: Border(bottom: BorderSide(color: DeckPalette.border)),
      ),
      child: Row(
        children: [
          IconBtn(
            icon: Icons.close,
            tooltip: strings.clearSelection,
            onTap: () => clearSelection(ref),
          ),
          const SizedBox(width: DeckSpace.sm),
          Text(
            strings.selectedCount(count),
            style: TextStyle(
              fontSize: DeckType.title,
              fontWeight: FontWeight.w700,
              color: DeckPalette.text,
            ),
          ),
          const SizedBox(width: DeckSpace.md),
          DeckLinkButton(
            label: strings.selectAllBoard,
            dense: true,
            onTap: () => selectAllBoardCards(ref, board),
          ),
          const Spacer(),
          if (!isTouchPlatform(context))
            Row(
              children: [
                _KbHint(keys: '$modifier + 点击', label: strings.batchHintClick),
                const SizedBox(width: DeckSpace.xl),
                _KbHint(keys: 'Shift + 点击', label: strings.batchHintRange),
                const SizedBox(width: DeckSpace.xl),
                _KbHint(keys: '$modifier A', label: strings.batchHintAll),
              ],
            ),
        ],
      ),
    );
  }
}

class _KbHint extends StatelessWidget {
  const _KbHint({required this.keys, required this.label});

  final String keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            border: Border.all(color: DeckPalette.border),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            keys,
            style: TextStyle(
              fontSize: DeckType.micro,
              color: DeckPalette.faint,
              fontFamily: 'monospace',
            ),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
        ),
      ],
    );
  }
}

// ===========================================================================
// 底部批量动作条
// ===========================================================================

class _BatchButton extends StatelessWidget {
  const _BatchButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? DeckPalette.danger : DeckPalette.sub;
    return InkWell(
      borderRadius: DeckRadius.mdAll,
      onTap: onTap,
      child: SizedBox(
        width: 64,
        height: 48,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: DeckType.micro + 0.5, color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// 多选模式下的底部批量动作条。桌面横排图标按钮，手机可横向滑动并避开手势条。
class SelectionActionBar extends ConsumerWidget {
  const SelectionActionBar({super.key, required this.board});

  final DeckBoard board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = context.s;
    final compact = isCompactWidth(context);
    final cards = selectedBoardCards(board, ref.watch(selectedCardsProvider));
    if (cards.isEmpty) return const SizedBox.shrink();

    final allDone = cards.every((c) => c.isDone);

    final buttons = <Widget>[
      _BatchButton(
        icon: Icons.drive_file_move_outline,
        label: strings.batchMove,
        onTap: () => batchMoveFlow(context, ref, board, cards),
      ),
      _BatchButton(
        icon: Icons.label_outline,
        label: strings.batchAddLabels,
        onTap: () => batchLabelsFlow(context, ref, board, cards, remove: false),
      ),
      _BatchButton(
        icon: Icons.label_off_outlined,
        label: strings.batchRemoveLabels,
        onTap: () => batchLabelsFlow(context, ref, board, cards, remove: true),
      ),
      _BatchButton(
        icon: Icons.event_outlined,
        label: strings.batchDue,
        onTap: () => batchDueFlow(context, ref, board, cards),
      ),
      _BatchButton(
        icon: allDone ? Icons.undo : Icons.check_circle_outline,
        label: allDone ? strings.markUndone : strings.markDone,
        onTap: () => batchDoneFlow(context, ref, board, cards, done: !allDone),
      ),
      _BatchButton(
        icon: Icons.archive_outlined,
        label: strings.archive,
        onTap: () => batchArchiveFlow(context, ref, board, cards),
      ),
      _BatchButton(
        icon: Icons.delete_outline,
        label: strings.delete,
        danger: true,
        onTap: () => batchDeleteFlow(context, ref, board, cards),
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        border: Border(top: BorderSide(color: DeckPalette.border)),
      ),
      padding: compact
          ? const EdgeInsets.only(top: 4)
          : const EdgeInsets.fromLTRB(DeckSpace.lg, DeckSpace.sm,
              DeckSpace.lg, DeckSpace.sm),
      child: compact
          ? SafeArea(
              top: false,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: buttons),
              ),
            )
          : Row(
              children: [
                ...buttons,
                const Spacer(),
                DeckLinkButton(
                  label: strings.clearSelection,
                  dense: true,
                  color: DeckPalette.sub,
                  onTap: () => clearSelection(ref),
                ),
              ],
            ),
    );
  }
}

// ===========================================================================
// 执行编排：进度框 + 结果汇总 + 仅重试失败项
// ===========================================================================

class _Progress {
  const _Progress(this.done, this.total, this.title);
  final int done;
  final int total;
  final String title;
}

Future<BatchRunResult<DeckCard>?> _runWithProgress(
  BuildContext context,
  List<DeckCard> cards,
  BatchCardOp op,
) async {
  final progress = ValueNotifier<_Progress>(_Progress(0, cards.length, ''));
  // 进度框不允许点遮罩关闭：批量执行中关掉会让用户无法判断是否完成。
  unawaited(showDeckDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      final s = dialogContext.s;
      return PopScope(
        canPop: false,
        child: DeckDialog(
          title: s.selectedCount(cards.length),
          width: DeckDialogWidth.sm,
          onClose: null,
          actions: const [],
          child: ValueListenableBuilder<_Progress>(
            valueListenable: progress,
            builder: (context, value, _) {
              final ratio = value.total == 0
                  ? 0.0
                  : value.done / value.total;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: DeckRadius.smAll,
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 7,
                      backgroundColor: DeckPalette.surfaceHi,
                    ),
                  ),
                  const SizedBox(height: DeckSpace.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.batchProgress(value.done, value.total),
                        style: TextStyle(
                          fontSize: DeckType.caption,
                          color: DeckPalette.sub,
                        ),
                      ),
                    ],
                  ),
                  if (value.title.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      value.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: DeckType.caption,
                        color: DeckPalette.faint,
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      );
    },
  ));

  final result = await runBatch<DeckCard>(
    items: cards,
    op: op,
    onProgress: (done, total, card) =>
        progress.value = _Progress(done, total, card.title),
  );

  progress.dispose();
  if (context.mounted) {
    Navigator.of(context, rootNavigator: true).pop();
  }
  return result;
}

/// 返回 true 表示用户要求重试失败项。
Future<bool?> _showBatchSummary(
  BuildContext context,
  BatchRunResult<DeckCard> result,
) {
  final s = context.s;
  return showDeckDialog<bool>(
    context: context,
    builder: (dialogContext) => DeckDialog(
      title: s.batchResultTitle,
      width: DeckDialogWidth.sm,
      icon: result.hasFailure
          ? Icons.error_outline
          : Icons.check_circle_outline,
      iconTone:
          result.hasFailure ? DeckDialogTone.danger : DeckDialogTone.accent,
      onClose: () => Navigator.of(dialogContext).pop(false),
      actions: [
        if (result.failed.isNotEmpty)
          DeckButton(
            label: s.retryFailed(result.failed.length),
            kind: DeckButtonKind.primary,
            dense: true,
            onTap: () => Navigator.of(dialogContext).pop(true),
          ),
        DeckButton(
          label: s.close,
          kind: result.failed.isNotEmpty
              ? DeckButtonKind.ghost
              : DeckButtonKind.primary,
          dense: true,
          onTap: () => Navigator.of(dialogContext).pop(false),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (result.successCount > 0)
            _SummaryLine(
              icon: Icons.check_circle_outline,
              color: DeckPalette.ok,
              text: s.batchSuccess(result.successCount),
            ),
          if (result.skippedCount > 0)
            _SummaryLine(
              icon: Icons.remove_circle_outline,
              color: DeckPalette.sub,
              text: s.batchSkipped(result.skippedCount),
            ),
          if (result.failedCount > 0)
            _SummaryLine(
              icon: Icons.error_outline,
              color: DeckPalette.danger,
              text: s.batchFailed(result.failedCount),
            ),
        ],
      ),
    ),
  );
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
            ),
          ),
        ],
      ),
    );
  }
}

/// 跑一个批量动作：全成功直接收尾；有跳过/失败则弹汇总，失败可仅重试。
Future<void> executeBatch(
  BuildContext context,
  WidgetRef ref,
  List<DeckCard> cards,
  BatchCardOp op,
) async {
  var pending = cards;
  while (pending.isNotEmpty) {
    final result = await _runWithProgress(context, pending, op);
    if (result == null) break;
    if (!context.mounted) break;

    if (result.failed.isEmpty && result.skipped.isEmpty) break;

    final retry = await _showBatchSummary(context, result);
    if (!context.mounted) break;
    if (retry == true && result.failed.isNotEmpty) {
      pending = result.failed;
      continue;
    }
    break;
  }
  if (context.mounted) clearSelection(ref);
}

// ===========================================================================
// 各批量动作
// ===========================================================================

Future<void> batchMoveFlow(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  List<DeckCard> cards,
) async {
  final target = await showDeckChoice<DeckStack>(
    context: context,
    title: context.s.batchMoveTitle(cards.length),
    values: board.activeStacks,
    value: null,
    labelOf: (stack) => stack.title,
    icon: Icons.drive_file_move_outline,
  );
  if (target == null || !context.mounted) return;

  final actions = ref.read(deckActionsProvider);
  await executeBatch(context, ref, cards, (card) async {
    // 已在目标列：跳过，不产生多余的移动命令。
    if (card.stackId == target.id) return BatchItemOutcome.skipped;
    final ok = await actions.moveCard(board, card, target);
    return ok ? BatchItemOutcome.success : BatchItemOutcome.failed;
  });
}

class _LabelBatchChoice {
  const _LabelBatchChoice({required this.remove, required this.ids});
  final bool remove;
  final Set<int> ids;
}

Future<void> batchLabelsFlow(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  List<DeckCard> cards, {
  required bool remove,
}) async {
  if (board.labels.isEmpty) {
    // 没有标签可选：直接复用既有空态文案，不弹一个空弹窗。
    await showDeckDialog<void>(
      context: context,
      builder: (dialogContext) => DeckDialog(
        title: context.s.labelsField,
        width: DeckDialogWidth.sm,
        onClose: () => Navigator.of(dialogContext).pop(),
        actions: [
          DeckButton(
            label: context.s.close,
            kind: DeckButtonKind.primary,
            dense: true,
            onTap: () => Navigator.of(dialogContext).pop(),
          ),
        ],
        child: Text(
          context.s.noLabelsInBoard,
          style: DeckText.body(color: DeckPalette.sub),
        ),
      ),
    );
    return;
  }

  final choice = await showDeckDialog<_LabelBatchChoice>(
    context: context,
    builder: (dialogContext) => _BatchLabelsDialog(
      board: board,
      count: cards.length,
      initialRemove: remove,
    ),
  );
  if (choice == null || choice.ids.isEmpty || !context.mounted) return;

  final actions = ref.read(deckActionsProvider);

  await executeBatch(context, ref, cards, (card) async {
    final currentIds = card.labels.map((l) => l.id);
    final nextIds = choice.remove
        ? removeLabelIds(currentIds, choice.ids)
        : addLabelIds(currentIds, choice.ids);

    final changed = nextIds.length != card.labels.length ||
        nextIds.any((id) => !card.labels.any((l) => l.id == id));
    if (!changed) return BatchItemOutcome.skipped;

    final nextLabels =
        board.labels.where((l) => nextIds.contains(l.id)).toList();
    final ok =
        await actions.updateCard(board, card, labels: nextLabels);
    return ok ? BatchItemOutcome.success : BatchItemOutcome.failed;
  });
}

class _BatchLabelsDialog extends StatefulWidget {
  const _BatchLabelsDialog({
    required this.board,
    required this.count,
    required this.initialRemove,
  });

  final DeckBoard board;
  final int count;
  final bool initialRemove;

  @override
  State<_BatchLabelsDialog> createState() => _BatchLabelsDialogState();
}

class _BatchLabelsDialogState extends State<_BatchLabelsDialog> {
  late bool _remove = widget.initialRemove;
  final Set<int> _picked = {};

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return DeckDialog(
      title: s.batchLabelsTitle(widget.count),
      width: DeckDialogWidth.sm,
      onClose: () => Navigator.of(context).pop(),
      actions: [
        DeckButton(
          label: s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
        DeckButton(
          label: s.batchApply(widget.count),
          dense: true,
          onTap: _picked.isEmpty
              ? null
              : () => Navigator.of(context).pop(
                    _LabelBatchChoice(remove: _remove, ids: _picked),
                  ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _BatchSegment(
            left: s.batchTabAdd,
            right: s.batchTabRemove,
            rightSelected: _remove,
            onChanged: (remove) => setState(() {
              _remove = remove;
              _picked.clear();
            }),
          ),
          const SizedBox(height: DeckSpace.lg),
          Wrap(
            spacing: DeckSpace.md,
            runSpacing: DeckSpace.md,
            children: [
              for (final label in widget.board.labels)
                _BatchLabelChip(
                  label: label,
                  selected: _picked.contains(label.id),
                  onTap: () => setState(() {
                    if (!_picked.remove(label.id)) _picked.add(label.id);
                  }),
                ),
            ],
          ),
          const SizedBox(height: DeckSpace.lg),
          Text(
            _remove ? s.batchRemoveLabelsHint : s.batchAddLabelsHint,
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
          ),
        ],
      ),
    );
  }
}

class _BatchSegment extends StatelessWidget {
  const _BatchSegment({
    required this.left,
    required this.right,
    required this.rightSelected,
    required this.onChanged,
  });

  final String left;
  final String right;
  final bool rightSelected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: DeckPalette.bg,
        borderRadius: DeckRadius.mdAll,
        border: Border.all(color: DeckPalette.border),
      ),
      child: Row(
        children: [
          _segItem(left, !rightSelected, () => onChanged(false)),
          _segItem(right, rightSelected, () => onChanged(true)),
        ],
      ),
    );
  }

  Widget _segItem(String text, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? DeckPalette.surfaceHi : Colors.transparent,
            borderRadius: DeckRadius.smAll,
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: DeckType.body,
              fontWeight: FontWeight.w600,
              color: selected ? DeckPalette.text : DeckPalette.sub,
            ),
          ),
        ),
      ),
    );
  }
}

class _BatchLabelChip extends StatelessWidget {
  const _BatchLabelChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final DeckLabel label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = label.uiColor;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: selected ? 0.28 : 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: color.withValues(alpha: selected ? 0.9 : 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check, size: 12, color: DeckPalette.text),
              const SizedBox(width: 4),
            ],
            Text(
              label.title,
              style: TextStyle(
                fontSize: DeckType.caption,
                fontWeight: FontWeight.w600,
                color: selected ? DeckPalette.text : color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DueBatchChoice {
  const _DueBatchChoice({this.date, this.clear = false});
  final DateTime? date;
  final bool clear;
}

Future<void> batchDueFlow(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  List<DeckCard> cards,
) async {
  final choice = await showDeckDialog<_DueBatchChoice>(
    context: context,
    builder: (dialogContext) => _BatchDueDialog(count: cards.length),
  );
  if (choice == null || !context.mounted) return;

  final actions = ref.read(deckActionsProvider);
  final target = choice.date;
  final clear = choice.clear;

  bool sameDay(DateTime? a, DateTime? b) =>
      a != null &&
      b != null &&
      a.year == b.year &&
      a.month == b.month &&
      a.day == b.day;

  await executeBatch(context, ref, cards, (card) async {
    if (clear) {
      if (card.dueDate == null) return BatchItemOutcome.skipped;
      final ok =
          await actions.updateCard(board, card, clearDueDate: true);
      return ok ? BatchItemOutcome.success : BatchItemOutcome.failed;
    }
    if (target == null) return BatchItemOutcome.skipped;
    // 日期粒度相同就不重复写（批量设置通常只关心哪一天）。
    if (sameDay(card.dueDate, target)) return BatchItemOutcome.skipped;
    final ok = await actions.updateCard(board, card, dueDate: target);
    return ok ? BatchItemOutcome.success : BatchItemOutcome.failed;
  });
}

class _BatchDueDialog extends StatelessWidget {
  const _BatchDueDialog({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final now = DateTime.now();
    DateTime atDay(int offset) => DateTime(now.year, now.month, now.day)
        .add(Duration(days: offset));

    return DeckDialog(
      title: s.batchDueTitle(count),
      width: DeckDialogWidth.sm,
      onClose: () => Navigator.of(context).pop(),
      actions: [
        DeckButton(
          label: s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _DueShortcut(
                  icon: Icons.today_outlined,
                  title: s.dueToday,
                  date: atDay(0),
                ),
              ),
              const SizedBox(width: DeckSpace.md),
              Expanded(
                child: _DueShortcut(
                  icon: Icons.wb_sunny_outlined,
                  title: s.dueTomorrow,
                  date: atDay(1),
                ),
              ),
            ],
          ),
          const SizedBox(height: DeckSpace.md),
          Row(
            children: [
              Expanded(
                child: _DueShortcut(
                  icon: Icons.date_range_outlined,
                  title: s.dueThisWeek,
                  date: atDay(7 - now.weekday),
                ),
              ),
              const SizedBox(width: DeckSpace.md),
              Expanded(
                child: Builder(
                  builder: (tileContext) => _DueShortcut(
                    icon: Icons.event_outlined,
                    title: s.pickDate,
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: tileContext,
                        initialDate: now,
                        firstDate: DateTime(now.year - 2),
                        lastDate: DateTime(now.year + 5),
                      );
                      if (picked != null && context.mounted) {
                        Navigator.of(context)
                            .pop(_DueBatchChoice(date: picked));
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: DeckSpace.sm),
          DeckLinkButton(
            label: s.clearDate,
            color: DeckPalette.danger,
            dense: true,
            onTap: () => Navigator.of(context)
                .pop(const _DueBatchChoice(clear: true)),
          ),
        ],
      ),
    );
  }
}

class _DueShortcut extends StatelessWidget {
  const _DueShortcut({
    required this.icon,
    required this.title,
    this.date,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final DateTime? date;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: DeckRadius.mdAll,
      onTap: onTap ??
          () => Navigator.of(context).pop(_DueBatchChoice(date: date)),
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: DeckSpace.lg, vertical: DeckSpace.xl),
        decoration: BoxDecoration(
          color: DeckPalette.surface,
          borderRadius: DeckRadius.mdAll,
          border: Border.all(color: DeckPalette.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: DeckPalette.sub),
            const SizedBox(width: DeckSpace.md),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: DeckType.body,
                  fontWeight: FontWeight.w600,
                  color: DeckPalette.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> batchDoneFlow(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  List<DeckCard> cards, {
  required bool done,
}) async {
  final actions = ref.read(deckActionsProvider);
  await executeBatch(context, ref, cards, (card) async {
    if (card.isDone == done) return BatchItemOutcome.skipped;
    final ok = await actions.setCardDone(board, card, done);
    return ok ? BatchItemOutcome.success : BatchItemOutcome.failed;
  });
}

Future<void> batchArchiveFlow(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  List<DeckCard> cards,
) async {
  // 数量大时二次确认；少量归档与既有单卡/批量行为一致，不打断。
  if (cards.length > 50) {
    final ok = await confirm(
      context,
      title: context.s.selectedCount(cards.length),
      detail: context.s.batchArchiveLargeDetail,
      danger: true,
      confirmLabel: context.s.archiveSelected,
    );
    if (!ok) return;
  }
  if (!context.mounted) return;

  final actions = ref.read(deckActionsProvider);
  await executeBatch(context, ref, cards, (card) async {
    final ok = await actions.archiveCard(board, card);
    return ok ? BatchItemOutcome.success : BatchItemOutcome.failed;
  });
}

Future<void> batchDeleteFlow(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  List<DeckCard> cards,
) async {
  final ok = await confirm(
    context,
    title: context.s.selectedCount(cards.length),
    detail: context.s.deleteCardDetail,
    danger: true,
    confirmLabel: context.s.deleteSelected,
  );
  if (!ok || !context.mounted) return;

  final actions = ref.read(deckActionsProvider);
  await executeBatch(context, ref, cards, (card) async {
    final ok = await actions.deleteCard(board, card);
    return ok ? BatchItemOutcome.success : BatchItemOutcome.failed;
  });
}

// ===========================================================================
// 桌面右键菜单（与卡片 ⋮ 菜单共用同一套条目与动作分发）
// ===========================================================================

List<PopupMenuEntry<String>> cardMenuEntries(
  BuildContext context,
  DeckBoard board,
  DeckCard card,
) {
  final s = context.s;
  return [
    PopupMenuItem(value: 'edit', height: 34, child: Text(s.editCard)),
    PopupMenuItem(
      value: 'done',
      height: 34,
      child: Text(card.isDone ? s.markUndone : s.markDone),
    ),
    PopupMenuItem(value: 'select', height: 34, child: Text(s.selectCards)),
    for (final stack in board.activeStacks)
      PopupMenuItem(
        value: 'move:${stack.id}',
        height: 34,
        enabled: stack.id != card.stackId,
        child: Text(s.moveToStack(stack.title)),
      ),
    const PopupMenuDivider(),
    PopupMenuItem(value: 'archive', height: 34, child: Text(s.archive)),
    PopupMenuItem(value: 'delete', height: 34, child: Text(s.delete)),
  ];
}

Future<void> dispatchCardMenuAction(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  DeckCard card,
  String value,
) async {
  final actions = ref.read(deckActionsProvider);
  switch (value) {
    case 'edit':
      await showCardDetail(context, board: board, card: card);
    case 'done':
      await actions.setCardDone(board, card, !card.isDone);
    case 'select':
      toggleCardSelection(ref, card.id);
      ref.read(selectionAnchorProvider.notifier).state = card.id;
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
    default:
      if (value.startsWith('move:')) {
        final stackId = int.parse(value.substring(5));
        final target = board.stackById(stackId);
        if (target != null) {
          await actions.moveCard(board, card, target);
        }
      }
  }
}

Future<void> showCardContextMenu(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  DeckCard card,
  Offset globalPosition,
) async {
  final selected = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      globalPosition.dx,
      globalPosition.dy,
      globalPosition.dx,
      globalPosition.dy,
    ),
    color: DeckPalette.surfaceHi,
    items: cardMenuEntries(context, board, card),
  );
  if (selected == null || !context.mounted) return;
  await dispatchCardMenuAction(context, ref, board, card, selected);
}
