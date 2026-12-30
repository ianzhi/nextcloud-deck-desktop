// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_nc_deck/src/state/card_filters.dart';
import 'package:flutter_nc_deck/src/state/saved_views.dart';
import 'package:flutter_nc_deck/src/ui/features/board/saved_views.dart';

/// 看板筛选：头部一个漏斗按钮 + 一个锚定面板 + 生效后的条件条。
///
/// 为什么不是一个常驻的标签胶囊条（老做法）：标签一多，那一行就变成第二条
/// 工具栏，而且只能筛标签和负责人。现在筛选是「收窄视线」的工具——进去低门槛
/// （头部按钮）、出来清楚（条件条上每个胶囊能单独摘掉）、状态自证（列头变成
/// 「命中 / 总数」，无命中的列直接写明原因）。
///
/// 勾选即生效，没有「应用」按钮：筛选是在调视野，多一次确认只会让人反复开关。
/// 条件也不落盘（见 [CardFilters]）：切走再回来就清空，免得下次以为卡片丢了。
///
/// 筛选结果同时作用于列视图、到期视图和时间线——三处看到的卡片集合必须一致，
/// 否则切换视图会像丢数据。

/// 当前筛选命中的卡片（整块看板范围）。
List<DeckCard> filterBoardCards(
  DeckBoard board,
  CardFilters filters, {
  Set<int> unreadCardIds = const {},
  DateTime? now,
}) {
  final all = [
    for (final stack in board.activeStacks) ...stack.activeCards,
  ];
  if (filters.isEmpty) return all;
  final matches = filters.matcher(now: now, unreadCardIds: unreadCardIds);
  return all.where(matches).toList();
}

/// 「只看有未读评论」开着时才去取未读集合：那个 provider 要把每块板的详情
/// 过一遍，常驻订阅会拖慢首屏，离线时更明显。
Set<int> unreadIdsFor(WidgetRef ref, DeckBoard board, CardFilters filters) {
  if (!filters.unreadOnly) return const {};
  final hits = ref.watch(unreadCommentsProvider).valueOrNull;
  if (hits == null) return const {};
  return {
    for (final hit in hits)
      if (hit.board.id == board.id) hit.card.id,
  };
}

/// 头部工具区里的「筛选」入口。
///
/// 生效时变成 accent 底 + 条件数徽标，一抬眼就知道「现在看到的不是全部卡片」。
/// 面板用 [MenuAnchor] 锚在按钮下方，点面板外面就收起。
class BoardFilterButton extends ConsumerStatefulWidget {
  const BoardFilterButton({
    super.key,
    required this.board,
    this.compact = false,
  });

  final DeckBoard board;

  /// 手机上只放图标：标题栏只有一条，文字会把右侧动作挤掉。
  final bool compact;

  @override
  ConsumerState<BoardFilterButton> createState() => _BoardFilterButtonState();
}

class _BoardFilterButtonState extends ConsumerState<BoardFilterButton> {
  /// 自己持有控制器，而不是 [MenuController.maybeOf] 去祖先里找：
  /// 按钮的 context 在 MenuAnchor **之上**，那里查不到控制器（查到的永远是
  /// null，点了没反应）。
  final MenuController _controller = MenuController();

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(cardFiltersProvider);
    final active = !filters.isEmpty;

    final button = MouseRegion(
      cursor: DeckCursor.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () =>
            _controller.isOpen ? _controller.close() : _controller.open(),
        child: Container(
          height: DeckSize.iconBtn,
          width: widget.compact ? DeckSize.iconBtn : null,
          padding: EdgeInsets.symmetric(horizontal: widget.compact ? 0 : 9),
          decoration: BoxDecoration(
            color: active
                ? DeckPalette.accent.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: DeckRadius.smAll,
            border: Border.all(
              color: active
                  ? DeckPalette.accent.withValues(alpha: 0.42)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.filter_alt_outlined,
                size: 14,
                color: active ? DeckPalette.accent : DeckPalette.sub,
              ),
              if (!widget.compact) ...[
                const SizedBox(width: 6),
                Text(
                  context.s.filter,
                  style: TextStyle(
                    fontSize: DeckType.body,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? DeckPalette.text : DeckPalette.sub,
                  ),
                ),
              ],
              if (active) ...[
                SizedBox(width: widget.compact ? 2 : 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  constraints: const BoxConstraints(minWidth: 16),
                  height: 16,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: DeckPalette.accent,
                    borderRadius: DeckRadius.xlAll,
                  ),
                  child: Text(
                    '${filters.activeCount}',
                    style: const TextStyle(
                      fontSize: DeckType.micro,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    return MenuAnchor(
      controller: _controller,
      alignmentOffset: const Offset(0, 6),
      // 按钮贴在看板头部最右，面板必须右对齐，否则会顶出窗口右边被裁掉。
      style: MenuStyle(
        alignment: Alignment.bottomRight,
        backgroundColor: WidgetStatePropertyAll(DeckPalette.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        elevation: const WidgetStatePropertyAll(14),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: DeckRadius.lgAll,
            side: BorderSide(color: DeckPalette.border),
          ),
        ),
      ),
      menuChildren: [
        _FilterPanel(board: widget.board, controller: _controller),
      ],
      builder: (context, controller, child) => Semantics(
        button: true,
        label: context.s.filter,
        child: button,
      ),
    );
  }
}

/// 筛选面板。
///
/// 四组条件按「用户怎么想」排序：标签（这事属于谁）→ 到期（什么时候要）→
/// 指派给（谁来干）→ 其他（把噪音关掉）。每组都带数量，用户才知道勾下去
/// 会剩几张，而不是盲勾。
class _FilterPanel extends ConsumerWidget {
  const _FilterPanel({
    required this.board,
    this.controller,
    this.onClose,
    this.compact = false,
  });

  final DeckBoard board;

  /// 桌面是从按钮下方弹出的菜单，收起走 [MenuController]；
  /// 手机是底部弹出层，收起改成 pop 当前路由（[onClose]）。
  final MenuController? controller;
  final VoidCallback? onClose;

  /// 手机上撑满屏宽，桌面上固定 332。
  final bool compact;

  void _close() {
    final close = onClose;
    if (close != null) {
      close();
    } else {
      controller?.close();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(cardFiltersProvider);
    final myUid = ref.watch(activeAccountProvider)?.username ?? '';
    final all = [
      for (final stack in board.activeStacks) ...stack.activeCards,
    ];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    int countWhere(bool Function(DeckCard) test) => all.where(test).length;

    final meCount = countWhere((c) => c.assignedUsers.contains(myUid));
    final noneCount = countWhere((c) => c.assignedUsers.isEmpty);
    final otherCount = all.length - meCount - noneCount;
    final hasLabeledCards =
        board.labels.isNotEmpty && all.any((c) => c.labels.isNotEmpty);
    final unreadIds = unreadIdsFor(ref, board, filters);
    final hit = filterBoardCards(
      board,
      filters,
      unreadCardIds: unreadIds,
      now: today,
    ).length;

    void update(CardFilters Function(CardFilters) f) =>
        ref.read(cardFiltersProvider.notifier).update(f);

    return SizedBox(
      width: compact ? double.infinity : 332,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 4),
            child: Row(
              children: [
                Text(
                  context.s.filterTitle,
                  style: TextStyle(
                    fontSize: DeckType.label,
                    fontWeight: FontWeight.w700,
                    color: DeckPalette.text,
                  ),
                ),
                const Spacer(),
                if (!filters.isEmpty)
                  _GhostAction(
                    label: context.s.filterClearAll,
                    onTap: () => ref.read(cardFiltersProvider.notifier).state =
                        const CardFilters(),
                  ),
              ],
            ),
          ),
          // 手机端把已保存视图放在筛选面板最顶部；桌面端走头部「视图」菜单，
          // 不在这块面板里重复。
          if (compact) SavedViewsStrip(board: board, onApplied: _close),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 一张卡都没打标签时，「标签」整组是四行 0，没有信息量。
                  if (hasLabeledCards) ...[
                    _GroupLabel(text: context.s.filterLabels),
                    for (final label in board.labels)
                      _CheckRow(
                        text: label.title,
                        dotColor: label.uiColor,
                        checked: filters.labels.contains(label.id),
                        count: countWhere(
                            (c) => c.labels.any((l) => l.id == label.id)),
                        onTap: () => update((f) => f.toggleLabel(label.id)),
                      ),
                  ],
                  _GroupLabel(text: context.s.filterDue),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                    child: DeckSegmented<DueFilter>(
                      values: DueFilter.values,
                      value: filters.due,
                      labelOf: (context, option) => switch (option) {
                        DueFilter.any => context.s.filterDueAny,
                        DueFilter.overdue => context.s.filterDueOverdue,
                        DueFilter.today => context.s.filterDueToday,
                        DueFilter.thisWeek => context.s.filterDueThisWeek,
                        DueFilter.none => context.s.filterDueNone,
                      },
                      onChanged: (option) =>
                          update((f) => f.copyWith(due: option)),
                      size: DeckSegSize.compact,
                      tone: DeckSegTone.accent,
                      fill: true,
                    ),
                  ),
                  _GroupLabel(text: context.s.filterAssignees),
                  _CheckRow(
                    text: context.s.filterAssigneeMe,
                    checked: filters.assignees.contains(myUid),
                    count: meCount,
                    onTap: () => update((f) => f.toggleAssignee(myUid)),
                  ),
                  _CheckRow(
                    text: context.s.filterAssigneeNone,
                    checked: filters.assignees.contains(unassignedKey),
                    count: noneCount,
                    onTap: () => update((f) => f.toggleAssignee(unassignedKey)),
                  ),
                  if (otherCount > 0)
                    _CheckRow(
                      text: context.s.filterAssigneeOthers,
                      checked: filters.assignees
                          .any((u) => u != myUid && u != unassignedKey),
                      count: otherCount,
                      onTap: () {
                        final others = <String>{
                          for (final c in all)
                            ...c.assignedUsers.where((u) => u != myUid),
                        };
                        update((f) {
                          final kept = f.assignees
                              .where((u) => u == myUid || u == unassignedKey);
                          final hasOthers = f.assignees
                              .any((u) => u != myUid && u != unassignedKey);
                          return f.copyWith(
                            assignees:
                                hasOthers ? {...kept} : {...kept, ...others},
                          );
                        });
                      },
                    ),
                  _GroupLabel(text: context.s.filterOther),
                  _CheckRow(
                    text: context.s.filterHideCompleted,
                    checked: filters.hideCompleted,
                    onTap: () => update(
                        (f) => f.copyWith(hideCompleted: !f.hideCompleted)),
                  ),
                  _CheckRow(
                    text: context.s.filterUnreadOnly,
                    checked: filters.unreadOnly,
                    onTap: () =>
                        update((f) => f.copyWith(unreadOnly: !f.unreadOnly)),
                  ),
                  const SizedBox(height: 6),
                ],
              ),
            ),
          ),
          Container(
            height: 38,
            padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: DeckPalette.border)),
            ),
            child: Row(
              children: [
                Text(
                  context.s.filterMatch(hit, all.length),
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: DeckPalette.faint,
                  ),
                ),
                const Spacer(),
                _PrimaryAction(
                  label: compact ? context.s.ok : context.s.filterCollapse,
                  onTap: _close,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 生效后的条件条：每个条件一个可摘掉的胶囊 + 清除 + 命中数。
///
/// 只在有筛选时占位置；没有筛选整条不渲染，看板高度不白掉 36。
class ActiveFilterBar extends ConsumerWidget {
  const ActiveFilterBar({super.key, required this.board});

  final DeckBoard board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(cardFiltersProvider);
    final activeView = ref.watch(activeSavedViewProvider);
    final dirty = ref.watch(savedViewDirtyProvider);
    final compact = MediaQuery.sizeOf(context).width < 720;
    // 激活了「仅记住模式、没有筛选条件」的视图时，条件条也得留着，
    // 否则用户找不到「退出 / 更新」入口。
    if (filters.isEmpty && activeView == null) {
      return const SizedBox.shrink();
    }

    final myUid = ref.watch(activeAccountProvider)?.username ?? '';
    // 只在「指派给某个具体的人」时才去要成员名单：没勾具体人时列表用不上，
    // 而这块名单是一次额外请求，不该为了一条条件条常驻订阅。
    final needsNames =
        filters.assignees.any((u) => u != myUid && u != unassignedKey);
    final participants = needsNames
        ? ref.watch(boardParticipantsProvider(board.id)).valueOrNull
        : null;
    final names = {
      for (final p in participants ?? const <DeckBoardParticipant>[])
        p.uid: p.displayName,
    };
    final all = [
      for (final stack in board.activeStacks) ...stack.activeCards,
    ];
    final unreadIds = unreadIdsFor(ref, board, filters);
    final hit = filterBoardCards(
      board,
      filters,
      unreadCardIds: unreadIds,
    ).length;

    final chips = <Widget>[];
    for (final id in filters.labels) {
      final label = board.labels.where((l) => l.id == id).firstOrNull;
      if (label == null) continue;
      chips.add(_Chip(
        keyText: context.s.filterLabels,
        value: label.title,
        color: label.uiColor,
        onRemove: () => ref
            .read(cardFiltersProvider.notifier)
            .update((f) => f.toggleLabel(id)),
      ));
    }
    if (filters.due != DueFilter.any) {
      chips.add(_Chip(
        keyText: context.s.filterDue,
        value: switch (filters.due) {
          DueFilter.any => context.s.filterDueAny,
          DueFilter.overdue => context.s.filterDueOverdue,
          DueFilter.today => context.s.filterDueToday,
          DueFilter.thisWeek => context.s.filterDueThisWeek,
          DueFilter.none => context.s.filterDueNone,
        },
        onRemove: () => ref
            .read(cardFiltersProvider.notifier)
            .update((f) => f.copyWith(due: DueFilter.any)),
      ));
    }
    if (filters.assignees.isNotEmpty) {
      final text = filters.assignees
          .map((uid) => switch (uid) {
                unassignedKey => context.s.filterAssigneeNone,
                final u when u == myUid => context.s.filterAssigneeMe,
                final u => names[u] ?? u,
              })
          .join('、');
      chips.add(_Chip(
        keyText: context.s.filterAssignees,
        value: text,
        onRemove: () => ref
            .read(cardFiltersProvider.notifier)
            .update((f) => f.copyWith(assignees: const <String>{})),
      ));
    }
    if (filters.hideCompleted) {
      chips.add(_Chip(
        keyText: context.s.filterHideCompleted,
        value: '',
        onRemove: () => ref
            .read(cardFiltersProvider.notifier)
            .update((f) => f.copyWith(hideCompleted: false)),
      ));
    }
    if (filters.unreadOnly) {
      chips.add(_Chip(
        keyText: context.s.filterUnreadOnly,
        value: '',
        onRemove: () => ref
            .read(cardFiltersProvider.notifier)
            .update((f) => f.copyWith(unreadOnly: false)),
      ));
    }

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 26),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: DeckPalette.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (activeView != null) ...[
                    _ActiveViewPill(name: activeView.name, modified: dirty),
                    const SizedBox(width: 8),
                  ],
                  for (final chip in chips) ...[chip, const SizedBox(width: 6)],
                  if (chips.length > 1)
                    _GhostAction(
                      label: context.s.filterClear,
                      icon: Icons.delete_outline,
                      onTap: () => ref
                          .read(cardFiltersProvider.notifier)
                          .state = const CardFilters(),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            context.s.filterShowing(hit, all.length),
            style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.sub,
            ),
          ),
          if (activeView != null) ...[
            const SizedBox(width: 4),
            if (compact)
              PopupMenuButton<String>(
                icon: Icon(Icons.more_horiz, size: 18, color: DeckPalette.sub),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 168),
                onSelected: (value) {
                  switch (value) {
                    case 'update':
                      updateActiveView(context, ref, board);
                    case 'saveAs':
                      showSaveViewDialog(context, ref, board);
                    case 'exit':
                      exitActiveView(ref);
                  }
                },
                itemBuilder: (_) => [
                  if (dirty)
                    PopupMenuItem(
                      value: 'update',
                      child: Text(context.s.updateView),
                    ),
                  PopupMenuItem(
                    value: 'saveAs',
                    child: Text(context.s.saveViewAs),
                  ),
                  PopupMenuItem(
                    value: 'exit',
                    child: Text(context.s.exitView),
                  ),
                ],
              )
            else ...[
              if (dirty)
                _GhostAction(
                  label: context.s.updateView,
                  icon: Icons.check,
                  onTap: () => updateActiveView(context, ref, board),
                ),
              _GhostAction(
                label: context.s.saveViewAs,
                onTap: () => showSaveViewDialog(context, ref, board),
              ),
              _GhostAction(
                label: context.s.exitView,
                onTap: () => exitActiveView(ref),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// 条件条最前面的「当前视图」胶囊：书签 + 名称，有未保存修改时给橙点和文案。
class _ActiveViewPill extends StatelessWidget {
  const _ActiveViewPill({required this.name, required this.modified});

  final String name;
  final bool modified;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: DeckPalette.accent.withValues(alpha: 0.12),
        borderRadius: DeckRadius.xlAll,
        border: Border.all(
          color: DeckPalette.accent.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.bookmark, size: 11, color: DeckPalette.accent),
          const SizedBox(width: 5),
          Text(
            name,
            style: TextStyle(
              fontSize: DeckType.micro,
              fontWeight: FontWeight.w700,
              color: DeckPalette.accent,
            ),
          ),
          if (modified) ...[
            const SizedBox(width: 6),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: DeckPalette.warn,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              context.s.viewModified,
              style: TextStyle(
                fontSize: DeckType.micro,
                color: DeckPalette.warn,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 面板里的一行复选：勾选框 + 文字 + 右侧数量。
class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.text,
    required this.checked,
    required this.onTap,
    this.count,
    this.dotColor,
  });

  final String text;
  final bool checked;
  final VoidCallback onTap;
  final int? count;

  /// 标签行带一个色点，颜色和看板上那张标签一致。
  final Color? dotColor;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: DeckCursor.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 28,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: DeckRadius.smAll,
            color: checked
                ? DeckPalette.accent.withValues(alpha: 0.10)
                : Colors.transparent,
          ),
          child: Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: checked ? DeckPalette.accent : Colors.transparent,
                  borderRadius: DeckRadius.xsAll,
                  border: Border.all(
                    color: checked ? DeckPalette.accent : DeckPalette.border,
                    width: 1.5,
                  ),
                ),
                child: checked
                    ? const Icon(Icons.check, size: 10, color: Colors.white)
                    : null,
              ),
              const SizedBox(width: 8),
              if (dotColor != null) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration:
                      BoxDecoration(color: dotColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.body,
                    fontWeight: checked ? FontWeight.w600 : FontWeight.w400,
                    color: DeckPalette.text,
                  ),
                ),
              ),
              if (count != null)
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: DeckType.micro,
                    color: DeckPalette.faint,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
      child: Text(
        text,
        style: TextStyle(fontSize: DeckType.micro, color: DeckPalette.faint),
      ),
    );
  }
}

/// 条件条上的胶囊：`标签 需要操作 ×`，× 单独响应点击。
class _Chip extends StatelessWidget {
  const _Chip({
    required this.keyText,
    required this.value,
    required this.onRemove,
    this.color,
  });

  final String keyText;
  final String value;
  final VoidCallback onRemove;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 22,
      padding: const EdgeInsets.only(left: 8, right: 3),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: DeckRadius.xlAll,
        border: Border.all(color: DeckPalette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            keyText,
            style:
                TextStyle(fontSize: DeckType.micro, color: DeckPalette.faint),
          ),
          if (value.isNotEmpty) ...[
            const SizedBox(width: 5),
            if (color != null) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 4),
            ],
            Text(
              value,
              style: TextStyle(
                fontSize: DeckType.micro,
                fontWeight: FontWeight.w600,
                color: DeckPalette.text,
              ),
            ),
          ],
          const SizedBox(width: 2),
          MouseRegion(
            cursor: DeckCursor.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onRemove,
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Icon(Icons.close, size: 11, color: DeckPalette.faint),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GhostAction extends StatelessWidget {
  const _GhostAction({required this.label, required this.onTap, this.icon});

  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: DeckCursor.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 12, color: DeckPalette.sub),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style:
                    TextStyle(fontSize: DeckType.micro, color: DeckPalette.sub),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrimaryAction extends StatelessWidget {
  const _PrimaryAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: DeckCursor.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: DeckPalette.accent,
            borderRadius: DeckRadius.xsAll,
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: DeckType.micro,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

/// 手机上的筛选入口：同一块面板，从底部弹出。
///
/// 桌面那个 MenuAnchor 是「贴着按钮往下展开」的小弹层，手机上它只有 332 宽、
/// 选项压在标题栏下面，拇指也够不准。底部层撑满屏宽，48 高的行更好点。
Future<void> showFilterSheet(BuildContext context, DeckBoard board) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) => DecoratedBox(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        border: Border(top: BorderSide(color: DeckPalette.border)),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.86,
          ),
          child: _FilterPanel(
            board: board,
            compact: true,
            onClose: () => Navigator.of(sheetContext).pop(),
          ),
        ),
      ),
    ),
  );
}
