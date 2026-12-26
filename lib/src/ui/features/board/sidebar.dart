// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/platform.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/notification_inbox_state.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/add_account_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/board/board_menu.dart';
import 'package:flutter_nc_deck/src/ui/features/search/search_sheet.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/avatar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_nc_deck/src/ui/widgets/unread_badge.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 左侧看板列表。Deck 的一级对象就是 Board，这里就是全部看板。
///
/// 桌面上可以收起成 56 宽的图标条（窗口偏好，存进设置）；手机上永远是抽屉，
/// 收起状态不生效。
class Sidebar extends ConsumerStatefulWidget {
  const Sidebar({super.key, this.width = 236});

  /// 展开时的宽度；窄屏抽屉里给 [double.infinity]，铺满抽屉。
  final double width;

  /// 收起后的宽度：一个图标加左右留白。
  static const double collapsedWidth = DeckSize.sidebarRail;

  @override
  ConsumerState<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends ConsumerState<Sidebar> {
  bool _creating = false;
  bool _showArchived = false;
  final TextEditingController _controller = TextEditingController();
  final FocusNode _createFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    // 和看板列一样：失焦且没内容就收起，别一直挂着一个输入框。
    _createFocus.addListener(() {
      if (!_createFocus.hasFocus &&
          _creating &&
          _controller.text.trim().isEmpty) {
        setState(() => _creating = false);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _createFocus.dispose();
    super.dispose();
  }

  void _cancelCreate() {
    _createFocus.unfocus();
    // 手机上没有 Esc：取消按钮要顺手把软键盘收掉，否则输入框没了键盘还挂着。
    FocusManager.instance.primaryFocus?.unfocus();
    if (_creating) setState(() => _creating = false);
  }

  Future<void> _create() async {
    final title = _controller.text.trim();
    if (title.isEmpty) {
      setState(() => _creating = false);
      return;
    }
    await ref.read(deckActionsProvider).createBoard(title);
    if (!mounted) return;
    _controller.clear();
    setState(() => _creating = false);
  }

  void _setCollapsed(bool value) {
    ref.read(accountActionsProvider).setSidebarCollapsed(value);
  }

  @override
  Widget build(BuildContext context) {
    final boardsAsync = ref.watch(boardsProvider);
    final selected = ref.watch(currentBoardIdProvider);
    final collapsed = !isCompactWidth(context) &&
        (ref.watch(settingsProvider).valueOrNull?.sidebarCollapsed ?? false);

    final boards = boardsAsync.valueOrNull ?? const <DeckBoard>[];
    final active = boards.where((b) => !b.archived).toList();
    final archived = boards.where((b) => b.archived).toList();

    return Container(
      width: collapsed ? Sidebar.collapsedWidth : widget.width,
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        border: Border(right: BorderSide(color: DeckPalette.border)),
      ),
      child: collapsed
          ? _CollapsedRail(
              active: active,
              selected: selected,
              onExpand: () => _setCollapsed(false),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _BrandRow(
                  // 抽屉里没有收起概念（抽屉自己会收），只有桌面侧栏才给开关。
                  onToggle: isCompactWidth(context)
                      ? null
                      : () => _setCollapsed(!collapsed),
                ),
                const _SearchEntry(),
                // 「我的一天」在列表上方单列一条：它是跨看板的入口，不是某块看板，
                // 混进列表里会让人以为是一块叫这个名字的看板。
                const _MyDayEntry(),
                // 通知放在「我的一天」下面：都是跨看板的入口，和看板列表分开。
                const _NotificationsEntry(),
                // 回收站紧跟通知：同样是跨看板的入口，进去只换右侧内容。
                const _TrashEntry(),
                const DeckHairline(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      DeckSpace.xxl, DeckSpace.xl, DeckSpace.md, DeckSpace.xs),
                  child: Row(
                    children: [
                      Text(
                        context.s.boards.toUpperCase(),
                        style: TextStyle(
                          fontSize: DeckType.micro,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.8,
                          color: DeckPalette.faint,
                        ),
                      ),
                      const SizedBox(width: 6),
                      boardsAsync.maybeWhen(
                        data: (boards) => Text(
                          '${boards.length}',
                          style: TextStyle(
                              fontSize: DeckType.micro,
                              color: DeckPalette.faint),
                        ),
                        orElse: () => const SizedBox.shrink(),
                      ),
                      const Spacer(),
                      IconBtn(
                        icon: Icons.refresh,
                        tooltip: context.s.refreshBoards,
                        onTap: () async {
                          ref.read(panelErrorProvider.notifier).state = null;
                          await ref
                              .read(syncControllerProvider.notifier)
                              .flush();
                          ref.invalidate(boardsProvider);
                          ref.invalidate(boardProvider);
                        },
                      ),
                      IconBtn(
                        icon: Icons.add,
                        tooltip: context.s.newBoard,
                        onTap: () => setState(() => _creating = !_creating),
                      ),
                    ],
                  ),
                ),
                if (_creating)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.escape):
                            _cancelCreate,
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: DeckField(
                              controller: _controller,
                              focusNode: _createFocus,
                              autofocus: true,
                              dense: true,
                              hint: context.s.newBoardHint,
                              onSubmitted: (_) => _create(),
                            ),
                          ),
                          const SizedBox(width: 4),
                          // 桌面上按 Esc 就行，手机上只有这根明确的「取消」。
                          IconBtn(
                            icon: Icons.close,
                            tooltip: context.s.cancel,
                            onTap: _cancelCreate,
                          ),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: boardsAsync.when(
                    loading: () => const Center(
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 1.8),
                      ),
                    ),
                    error: (e, _) => Padding(
                      padding: const EdgeInsets.all(DeckSpace.xl),
                      child: Text(
                        '$e',
                        style: TextStyle(
                            fontSize: DeckType.caption,
                            color: DeckPalette.danger),
                      ),
                    ),
                    data: (boards) {
                      if (boards.isEmpty) {
                        return EmptyHint(
                          icon: Icons.dashboard_outlined,
                          title: context.s.boardsEmpty,
                          detail: context.s.boardsEmptyHint,
                        );
                      }
                      return ListView(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        children: [
                          for (final board in active)
                            _BoardTile(
                                board: board, selected: board.id == selected),
                          if (archived.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            // 归档不等于删除：收起来，但一定要有地方点开。
                            InkWell(
                              mouseCursor: DeckCursor.click,
                              borderRadius: DeckRadius.mdAll,
                              onTap: () => setState(
                                  () => _showArchived = !_showArchived),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 7),
                                child: Row(
                                  children: [
                                    Icon(
                                      _showArchived
                                          ? Icons.expand_more
                                          : Icons.chevron_right,
                                      size: 14,
                                      color: DeckPalette.faint,
                                    ),
                                    const SizedBox(width: 2),
                                    Expanded(
                                      child: Text(
                                        context.s.archivedBoards,
                                        style: TextStyle(
                                          fontSize: DeckType.caption,
                                          color: DeckPalette.faint,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${archived.length}',
                                      style: TextStyle(
                                        fontSize: DeckType.caption,
                                        color: DeckPalette.faint,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_showArchived)
                              for (final board in archived)
                                _BoardTile(
                                  board: board,
                                  selected: board.id == selected,
                                  archived: true,
                                ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                // 窄屏的抽屉只是看板列表：账号在「我的」里，这里不必再放一份。
                if (!isCompactWidth(context)) ...[
                  const DeckHairline(),
                  const AccountSwitcher(),
                ],
              ],
            ),
    );
  }
}

/// 侧栏顶部：应用标识 + 收起开关。
/// 只做定位，不做装饰——下面紧跟着搜索和导航，再来一块彩色头部就太吵了。
///
/// 收起/展开是**同一个开关**：展开时在品牌行右端，收起后在图标条顶部，
/// 同一个分栏图标、同一个位置感，不用去找第二个按钮。
class _BrandRow extends StatelessWidget {
  const _BrandRow({this.onToggle});

  /// 收起/展开侧栏；移动端抽屉里为 null（不显示开关）。
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 2),
      child: Row(
        children: [
          Container(
            width: DeckSize.brandMark,
            height: DeckSize.brandMark,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  DeckPalette.accent,
                  DeckPalette.accent.withValues(alpha: 0.55),
                ],
              ),
              borderRadius: DeckRadius.xsAll,
            ),
            child:
                Icon(Icons.dashboard_rounded, size: 12, color: DeckPalette.bg),
          ),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Text(
              'Deck Desktop',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: DeckType.label,
                fontWeight: FontWeight.w700,
                color: DeckPalette.text,
              ),
            ),
          ),
          if (onToggle != null)
            SidebarToggle(
              collapsed: false,
              tooltip: context.s.sidebarCollapse,
              onTap: onToggle!,
            ),
        ],
      ),
    );
  }
}

/// 侧栏收起/展开的唯一开关。
///
/// 展开态在品牌行右端（朝内箭头），收起态在图标条顶部（朝外箭头）；
/// 图标是同一个「分栏」形状，只换箭头方向，用户一眼知道是同一个东西。
class SidebarToggle extends StatelessWidget {
  const SidebarToggle({
    super.key,
    required this.collapsed,
    required this.tooltip,
    required this.onTap,
  });

  /// true = 当前是收起态，点一下会展开。
  final bool collapsed;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        borderRadius: DeckRadius.smAll,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.smAll,
          onTap: onTap,
          child: SizedBox(
            width: DeckSize.panelToggle,
            height: DeckSize.panelToggle,
            child: Icon(
              collapsed ? Icons.last_page : Icons.first_page,
              size: 15,
              color: DeckPalette.faint,
            ),
          ),
        ),
      ),
    );
  }
}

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
        const _RailIcon(
            view: PanelView.notifications, icon: Icons.notifications_none),
        const _RailIcon(view: PanelView.trash, icon: Icons.delete_outline),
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

/// 底部账号区：一行账号 + 一行设置。
///
/// 账号这一行点开是账号菜单（切换 / 添加 / 删除都在里面），设置这一行点开
/// 才进设置页。以前两者合一，点账号会跳到一个整页的设置页，只想换账号
/// 得在两页之间来回；现在换账号是一步的事，设置是另一个明确的入口。
class AccountSwitcher extends ConsumerWidget {
  const AccountSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(activeAccountProvider);

    // 账号和设置在底部同一行：左边是「我是谁 + 切换」，右边是齿轮。
    // 分成上下两行时，设置会看着像第三条导航，重心也散。
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
      child: Row(
        children: [
          Expanded(child: _AccountMenuButton(account: account)),
          Container(
            width: 1,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            color: DeckPalette.border,
          ),
          const _SettingsButton(),
        ],
      ),
    );
  }
}

/// 底部右侧的齿轮：进设置页。和账号行并排，不单独占一行。
class _SettingsButton extends ConsumerWidget {
  const _SettingsButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 许可协议 / 第三方组件挂在设置下面，进这俩二级面板时齿轮保持点亮。
    final view = ref.watch(panelViewProvider);
    final selected = view == PanelView.settings ||
        view == PanelView.licenses ||
        view == PanelView.thirdParty ||
        view == PanelView.donate;
    return Tooltip(
      message: context.s.settings,
      child: Material(
        color: selected
            ? DeckPalette.accent.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: DeckRadius.smAll,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.smAll,
          onTap: () {
            ref.read(panelErrorProvider.notifier).state = null;
            ref.read(panelViewProvider.notifier).state = PanelView.settings;
            ref.read(sidebarDrawerProvider.notifier).state = false;
          },
          child: SizedBox(
            width: DeckSize.iconBtn,
            height: DeckSize.iconBtn,
            child: Icon(
              Icons.settings_outlined,
              size: 16,
              color: selected ? DeckPalette.accent : DeckPalette.sub,
            ),
          ),
        ),
      ),
    );
  }
}

/// 账号行：点一下弹账号菜单。菜单里就是「切换 / 添加 / 删除」三件事。
class _AccountMenuButton extends ConsumerWidget {
  const _AccountMenuButton({required this.account, this.compact = false});

  final DeckAccount? account;

  /// 图标条模式：只画头像，不带名字和箭头。
  final bool compact;

  Future<void> _openMenu(
    BuildContext context,
    WidgetRef ref,
    Offset globalPosition,
  ) async {
    final settings = ref.read(settingsProvider).valueOrNull;
    final accounts = settings?.accounts ?? const <DeckAccount>[];
    final activeId = ref.read(activeAccountProvider)?.id;

    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final size = overlay?.size ?? MediaQuery.sizeOf(context);
    final local = overlay?.globalToLocal(globalPosition) ?? globalPosition;

    final picked = await showMenu<String>(
      context: context,
      color: DeckPalette.surfaceHi,
      // 账号区在底部：菜单往上弹，不然会超出窗口。
      position: RelativeRect.fromLTRB(
        local.dx,
        local.dy,
        size.width - local.dx,
        size.height - local.dy,
      ),
      items: [
        for (final a in accounts)
          PopupMenuItem<String>(
            value: 'account:${a.id}',
            height: 40,
            child: Row(
              children: [
                AccountAvatar(account: a, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        a.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: DeckType.body,
                          fontWeight: a.id == activeId
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: a.id == activeId
                              ? DeckPalette.accent
                              : DeckPalette.text,
                        ),
                      ),
                      Text(
                        '@ ${a.host}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: DeckType.micro, color: DeckPalette.faint),
                      ),
                    ],
                  ),
                ),
                if (a.id == activeId)
                  Icon(Icons.check, size: 15, color: DeckPalette.accent),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'add',
          height: 36,
          child: Row(
            children: [
              Icon(Icons.person_add_alt, size: 15, color: DeckPalette.text),
              const SizedBox(width: 10),
              Text(context.s.addAccount,
                  style: TextStyle(
                      fontSize: DeckType.body, color: DeckPalette.text)),
            ],
          ),
        ),
        if (account != null)
          PopupMenuItem<String>(
            value: 'remove',
            height: 36,
            child: Row(
              children: [
                Icon(Icons.delete_outline, size: 15, color: DeckPalette.danger),
                const SizedBox(width: 10),
                Text(context.s.deleteActiveAccount,
                    style: TextStyle(
                        fontSize: DeckType.body, color: DeckPalette.danger)),
              ],
            ),
          ),
      ],
    );
    if (picked == null || !context.mounted) return;

    if (picked.startsWith('account:')) {
      final id = picked.substring('account:'.length);
      if (id == activeId) return;
      await ref.read(accountActionsProvider).switchAccount(id);
      return;
    }
    if (picked == 'add') {
      if (isCompactWidth(context)) {
        // 窄屏：「我的 → 账号」页里那段表单直接展开。
        // settings 在窄屏落到 index 4，也就是「我的」。
        ref.read(addAccountRequestProvider.notifier).state = true;
        ref.read(panelViewProvider.notifier).state = PanelView.settings;
        ref.read(sidebarDrawerProvider.notifier).state = false;
        return;
      }
      // 宽屏：设置页里的账号块已去掉，添加账号走自己的弹窗，不切页。
      await showAddAccountDialog(context);
      return;
    }
    if (picked == 'remove' && account != null) {
      final ok = await confirm(
        context,
        title: context.s.removeAccountTitle(account!.label),
        detail: context.s.removeAccountDetail,
        danger: true,
      );
      if (ok) {
        await ref.read(accountActionsProvider).removeAccount(account!.id);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = (Offset position) => _openMenu(context, ref, position);

    if (compact) {
      return Tooltip(
        message: account?.label ?? context.s.notConnected,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.mdAll,
          onTapDown: (d) => open(d.globalPosition),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: account != null
                ? AccountAvatar(account: account!, size: 26)
                : Icon(Icons.cloud_off_outlined,
                    size: 18, color: DeckPalette.faint),
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      borderRadius: DeckRadius.mdAll,
      child: InkWell(
        mouseCursor: DeckCursor.click,
        borderRadius: DeckRadius.mdAll,
        onTapDown: (d) => open(d.globalPosition),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              if (account != null)
                AccountAvatar(account: account!, size: 26)
              else
                Icon(Icons.cloud_off_outlined,
                    size: 16, color: DeckPalette.faint),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      account?.label ?? context.s.notConnected,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: DeckType.body,
                        fontWeight: FontWeight.w600,
                        color: DeckPalette.text,
                      ),
                    ),
                    Text(
                      account == null
                          ? context.s.tapToConnect
                          : '@ ${account!.host}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: DeckType.micro,
                        color: DeckPalette.faint,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.unfold_more, size: 15, color: DeckPalette.faint),
            ],
          ),
        ),
      ),
    );
  }
}

class _BoardTile extends ConsumerWidget {
  const _BoardTile({
    required this.board,
    required this.selected,
    this.archived = false,
  });

  final DeckBoard board;
  final bool selected;
  final bool archived;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: GestureDetector(
        // 右键就是这块看板的操作菜单：重命名、颜色、设置、归档、删除，
        // 不用先点进去再右上角找。
        onSecondaryTapDown: (details) => showBoardContextMenu(
          context: context,
          ref: ref,
          board: board,
          globalPosition: details.globalPosition,
        ),
        child: Material(
          color: selected ? DeckPalette.surfaceHi : Colors.transparent,
          borderRadius: DeckRadius.mdAll,
          child: InkWell(
            mouseCursor: DeckCursor.click,
            borderRadius: DeckRadius.mdAll,
            onTap: () {
              // 点看板有两个含义：选中它，并且回到看板面板。只改 id 不切面板的话，
              // 停在「我的一天」上点看板会毫无反应，看起来就像卡死在那一页。
              ref.read(panelViewProvider.notifier).state = PanelView.board;
              ref.read(deckActionsProvider).selectBoard(board.id);
              // 手机上选完看板就把抽屉收起来，别挡着列。
              ref.read(sidebarDrawerProvider.notifier).state = false;
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: board.uiColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      board.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: DeckType.body,
                        color: selected ? DeckPalette.text : DeckPalette.sub,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (archived)
                    IconBtn(
                      icon: Icons.unarchive_outlined,
                      tooltip: context.s.restore,
                      size: 14,
                      onTap: () => ref
                          .read(deckActionsProvider)
                          .setBoardArchived(board, false),
                    )
                  else if (board.archived)
                    Icon(Icons.archive_outlined,
                        size: 12, color: DeckPalette.faint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
