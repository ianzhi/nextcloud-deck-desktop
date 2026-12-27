// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../board_view.dart';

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
    // 卡片是带阴影 + 圆角描边的独立像素块：不隔离的话，一张卡 hover 变色、
    // 旁边拖动的落点线一闪，整列二十几张卡都要跟着重绘一遍（阴影和圆角裁剪
    // 在 raster 里都要开层）。包一层重绘边界，谁变谁重画。
    return RepaintBoundary(child: _tile(context, ref));
  }

  Widget _tile(BuildContext context, WidgetRef ref) {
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
