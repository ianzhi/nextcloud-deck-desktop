// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../sidebar.dart';

/// 顶部的全局搜索入口。搜索不属于某块看板，所以不在看板头里，
/// 而是和看板列表一起挂在侧栏——任何时候都能叫出来。
class _SearchEntry extends ConsumerWidget {
  const _SearchEntry();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: DeckPalette.surfaceHi,
              borderRadius: DeckRadius.mdAll,
              child: InkWell(
                mouseCursor: DeckCursor.click,
                borderRadius: DeckRadius.mdAll,
                onTap: () => showCardSearch(context, ref),
                child: Container(
                  height: DeckSize.search,
                  decoration: BoxDecoration(
                    border: Border.all(color: DeckPalette.border),
                    borderRadius: DeckRadius.mdAll,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      Icon(Icons.search, size: 15, color: DeckPalette.faint),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          context.s.searchTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: DeckType.body,
                            color: DeckPalette.sub,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: DeckPalette.surface,
                          border: Border.all(color: DeckPalette.border),
                          borderRadius: DeckRadius.xsAll,
                        ),
                        child: Text(
                          searchShortcutLabel,
                          style: TextStyle(
                            fontSize: DeckType.micro,
                            color: DeckPalette.faint,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 收起后的图标条：只剩图标 + 看板色点，鼠标悬停给名字。
class _CollapsedRail extends ConsumerWidget {
  const _CollapsedRail({
    required this.active,
    required this.selected,
    required this.onExpand,
  });

  final List<DeckBoard> active;
  final int? selected;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        const SizedBox(height: DeckSpace.md),
        SidebarToggle(
          collapsed: true,
          tooltip: context.s.sidebarExpand,
          onTap: onExpand,
        ),
        IconBtn(
          icon: Icons.search,
          tooltip: context.s.searchTitle,
          size: 15,
          onTap: () => showCardSearch(context, ref),
        ),
        const SizedBox(height: 4),
        const _RailIcon(view: PanelView.myDay, icon: Icons.wb_sunny_outlined),
        if (ref.watch(accountCapabilitiesProvider).notifications)
          const _RailIcon(
              view: PanelView.notifications, icon: Icons.notifications_none),
        const _RailIcon(view: PanelView.trash, icon: Icons.delete_outline),
        if (ref.watch(
            pomodoroSettingsProvider.select((s) => s.enabled)))
          const _RailIcon(
              view: PanelView.pomodoro, icon: Icons.timer_outlined),
        const SizedBox(height: 6),
        const DeckHairline(indent: 8),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 6),
            children: [
              for (final board in active)
                _BoardDot(board: board, selected: board.id == selected),
            ],
          ),
        ),
        const DeckHairline(indent: 8),
        const _RailAccount(),
      ],
    );
  }
}

/// 图标条上的一个跨看板入口。
class _RailIcon extends ConsumerWidget {
  const _RailIcon({required this.view, required this.icon});

  final PanelView view;
  final IconData icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(panelViewProvider) == view;
    final unread = view == PanelView.notifications
        ? ref.watch(notificationUnreadProvider)
        : 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconBtn(
            icon: icon,
            tooltip: switch (view) {
              PanelView.myDay => context.s.myDay,
              PanelView.notifications => context.s.notifications,
              PanelView.trash => context.s.boardTrash,
              PanelView.pomodoro => context.s.pomoTitle,
              _ => '',
            },
            size: 17,
            color: selected ? DeckPalette.accent : null,
            onTap: () {
              ref.read(panelErrorProvider.notifier).state = null;
              ref.read(panelViewProvider.notifier).state = view;
              switch (view) {
                case PanelView.myDay:
                  ref.read(myDayMountedProvider.notifier).state = true;
                case PanelView.notifications:
                  ref.read(notificationsMountedProvider.notifier).state = true;
                case PanelView.trash:
                  ref.read(boardTrashMountedProvider.notifier).state = true;
                default:
                  break;
              }
            },
          ),
          if (unread > 0)
            Positioned(
              right: 2,
              top: 2,
              child: UnreadBadge(count: unread),
            ),
        ],
      ),
    );
  }
}

/// 图标条上看板就是一个色点：颜色是看板自己的标识，选中的加个描边。
class _BoardDot extends ConsumerWidget {
  const _BoardDot({required this.board, required this.selected});

  final DeckBoard board;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Tooltip(
      message: board.title,
      child: InkWell(
        mouseCursor: DeckCursor.click,
        borderRadius: DeckRadius.mdAll,
        onTap: () {
          ref.read(panelViewProvider.notifier).state = PanelView.board;
          ref.read(deckActionsProvider).selectBoard(board.id);
        },
        onSecondaryTapDown: (details) => showBoardContextMenu(
          context: context,
          ref: ref,
          board: board,
          globalPosition: details.globalPosition,
        ),
        child: Container(
          height: DeckSize.navRow,
          alignment: Alignment.center,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: board.uiColor.withValues(alpha: selected ? 0.9 : 0.45),
              borderRadius: DeckRadius.xsAll,
              border: selected
                  ? Border.all(color: DeckPalette.text, width: 1.4)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// 图标条底部的账号区：头像进账号菜单，齿轮进设置。
class _RailAccount extends ConsumerWidget {
  const _RailAccount();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(activeAccountProvider);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: _AccountMenuButton(account: account, compact: true),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: IconBtn(
            icon: Icons.settings_outlined,
            tooltip: context.s.settings,
            size: 17,
            onTap: () =>
                ref.read(panelViewProvider.notifier).state = PanelView.settings,
          ),
        ),
      ],
    );
  }
}

/// 侧栏里的「通知」：角标是没读的条数。
class _NotificationsEntry extends ConsumerWidget {
  const _NotificationsEntry();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 纯本地空间没有服务器通知，整个入口隐藏。
    if (!ref.watch(accountCapabilitiesProvider).notifications) {
      return const SizedBox.shrink();
    }
    final selected = ref.watch(panelViewProvider) == PanelView.notifications;
    final unread = ref.watch(notificationUnreadProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Material(
        color: selected
            ? DeckPalette.accent.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: DeckRadius.mdAll,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.mdAll,
          onTap: () {
            ref.read(panelErrorProvider.notifier).state = null;
            ref.read(panelViewProvider.notifier).state =
                PanelView.notifications;
            ref.read(notificationsMountedProvider.notifier).state = true;
            // 抽屉里点完先收起来，否则新页面被盖在遮罩下面。
            ref.read(sidebarDrawerProvider.notifier).state = false;
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Row(
              children: [
                Icon(
                  Icons.notifications_none,
                  size: 16,
                  color: selected ? DeckPalette.accent : DeckPalette.sub,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.s.notifications,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.body,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? DeckPalette.accent : DeckPalette.text,
                    ),
                  ),
                ),
                UnreadBadge(count: unread),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 侧栏里的「回收站」：和「通知」一样是右侧面板的一种视图，
/// 点进去只换右侧内容，左侧侧栏一直挂着，不必再按返回退出来。
class _TrashEntry extends ConsumerWidget {
  const _TrashEntry();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(panelViewProvider) == PanelView.trash;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Material(
        color: selected
            ? DeckPalette.accent.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: DeckRadius.mdAll,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.mdAll,
          onTap: () {
            ref.read(panelErrorProvider.notifier).state = null;
            ref.read(panelViewProvider.notifier).state = PanelView.trash;
            // 没打开过就不挂那一页：进过一次之后常驻，切回来不重新拉取。
            ref.read(boardTrashMountedProvider.notifier).state = true;
            // 抽屉里点完先收起来，否则新页面被盖在遮罩下面。
            ref.read(sidebarDrawerProvider.notifier).state = false;
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Row(
              children: [
                Icon(
                  Icons.delete_outline,
                  size: 16,
                  color: selected ? DeckPalette.accent : DeckPalette.sub,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.s.boardTrash,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.body,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? DeckPalette.accent : DeckPalette.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 侧栏里的「番茄钟」：跨看板的专注计时面板；计时中在右侧显示剩余时间。
class _PomodoroEntry extends ConsumerWidget {
  const _PomodoroEntry();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      pomodoroSettingsProvider.select((s) => s.enabled),
    );
    if (!enabled) return const SizedBox.shrink();
    final selected = ref.watch(panelViewProvider) == PanelView.pomodoro;
    final active = ref.watch(
      pomodoroControllerProvider.select(
        (st) => st.periodStartedAt != null || st.running,
      ),
    );
    final remaining = ref.watch(
      pomodoroControllerProvider.select((st) => st.remainingSeconds),
    );
    final mm = (remaining ~/ 60).toString().padLeft(2, '0');
    final ss = (remaining % 60).toString().padLeft(2, '0');

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Material(
        color: selected
            ? DeckPalette.accent.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: DeckRadius.mdAll,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.mdAll,
          onTap: () {
            ref.read(panelErrorProvider.notifier).state = null;
            ref.read(panelViewProvider.notifier).state = PanelView.pomodoro;
            ref.read(sidebarDrawerProvider.notifier).state = false;
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Row(
              children: [
                Icon(
                  Icons.timer_outlined,
                  size: 16,
                  color: selected ? DeckPalette.accent : DeckPalette.sub,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.s.pomoTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.body,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.w400,
                      color:
                          selected ? DeckPalette.accent : DeckPalette.text,
                    ),
                  ),
                ),
                if (active)
                  Text(
                    '$mm:$ss',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: DeckPalette.accent,
                      fontFeatures: const [],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 侧栏顶部的「我的一天」：点进去是跨看板的今日清单，角标是今天要处理的数量。
class _MyDayEntry extends ConsumerWidget {
  const _MyDayEntry();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(panelViewProvider) == PanelView.myDay;
    final count = ref.watch(
      myDayBadgeProvider.select((value) => value.valueOrNull ?? 0),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
      child: Material(
        color: selected
            ? DeckPalette.accent.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: DeckRadius.mdAll,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.mdAll,
          onTap: () {
            ref.read(panelErrorProvider.notifier).state = null;
            ref.read(panelViewProvider.notifier).state = PanelView.myDay;
            ref.read(myDayMountedProvider.notifier).state = true;
            // 抽屉里点完先收起来，否则新页面被盖在遮罩下面。
            ref.read(sidebarDrawerProvider.notifier).state = false;
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Row(
              children: [
                Icon(
                  Icons.wb_sunny_outlined,
                  size: 16,
                  color: selected ? DeckPalette.accent : DeckPalette.sub,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.s.myDay,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.body,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? DeckPalette.accent : DeckPalette.text,
                    ),
                  ),
                ),
                UnreadBadge(count: count),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
