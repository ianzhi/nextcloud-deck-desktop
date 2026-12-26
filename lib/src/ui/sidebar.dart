// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import '../i18n/strings_scope.dart';
import '../state/notification_inbox_state.dart';
import '../state/providers.dart';
import 'avatar.dart';
import 'theme.dart';
import 'responsive.dart';
import 'unread_badge.dart';
import 'widgets.dart';
import 'design/components.dart';

/// 左侧看板列表。Deck 的一级对象就是 Board，这里就是全部看板。
class Sidebar extends ConsumerStatefulWidget {
  const Sidebar({super.key, this.width = 236});

  /// 分栏里固定 236；窄屏抽屉里给 [double.infinity]，铺满抽屉宽度。
  final double width;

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

  @override
  Widget build(BuildContext context) {
    final boardsAsync = ref.watch(boardsProvider);
    final selected = ref.watch(currentBoardIdProvider);

    return Container(
      width: widget.width,
      color: DeckPalette.surface.withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 「我的一天」在列表上方单列一条：它是跨看板的入口，不是某块看板，
          // 混进列表里会让人以为是一块叫这个名字的看板。
          const _MyDayEntry(),
          // 通知放在「我的一天」下面：都是跨看板的入口，和看板列表分开。
          const _NotificationsEntry(),
          // 回收站紧跟通知：同样是跨看板的入口，进去只换右侧内容。
          const _TrashEntry(),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
            child: Row(
              children: [
                Text(
                  context.s.boards,
                  style: TextStyle(
                    fontSize: DeckType.label,
                    fontWeight: FontWeight.w700,
                    color: DeckPalette.text,
                  ),
                ),
                const SizedBox(width: 6),
                boardsAsync.maybeWhen(
                  data: (boards) => Text(
                    '${boards.length}',
                    style: TextStyle(
                        fontSize: DeckType.caption, color: DeckPalette.faint),
                  ),
                  orElse: () => const SizedBox.shrink(),
                ),
                const Spacer(),
                IconBtn(
                  icon: Icons.refresh,
                  tooltip: context.s.refreshBoards,
                  onTap: () async {
                    ref.read(panelErrorProvider.notifier).state = null;
                    await ref.read(syncControllerProvider.notifier).flush();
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
                padding: const EdgeInsets.all(14),
                child: Text(
                  '$e',
                  style: TextStyle(
                      fontSize: DeckType.caption, color: DeckPalette.danger),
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
                final active = boards.where((b) => !b.archived).toList();
                final archived = boards.where((b) => b.archived).toList();
                return ListView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  children: [
                    for (final board in active)
                      _BoardTile(board: board, selected: board.id == selected),
                    if (archived.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      // 归档不等于删除：收起来，但一定要有地方点开。
                      InkWell(
                        mouseCursor: DeckCursor.click,
                        borderRadius: DeckRadius.mdAll,
                        onTap: () =>
                            setState(() => _showArchived = !_showArchived),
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
            const Divider(height: 1),
            const AccountSwitcher(),
          ],
        ],
      ),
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
            ref.read(panelViewProvider.notifier).state = PanelView.notifications;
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
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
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
                      color:
                          selected ? DeckPalette.accent : DeckPalette.text,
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

/// 底部账号区：头像 + 名称 + 服务器。
///
/// 不再挂一个独立的账号菜单：切换、添加、管理账号都收在「我的 / 设置」的
/// 账号页里，这里点一下就是过去那一页，避免两套入口说同样的话。
class AccountSwitcher extends ConsumerWidget {
  const AccountSwitcher({super.key});

  void _openAccounts(BuildContext context, WidgetRef ref) {
    ref.read(panelErrorProvider.notifier).state = null;
    ref.read(panelViewProvider.notifier).state = PanelView.settings;
    // 抽屉里点账号后先把自己收起来，否则设置页被盖在遮罩下面。
    ref.read(sidebarDrawerProvider.notifier).state = false;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(activeAccountProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 4, 8),
      child: Material(
        color: Colors.transparent,
        borderRadius: DeckRadius.mdAll,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.mdAll,
          onTap: () => _openAccounts(context, ref),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              children: [
                if (account != null)
                  AccountAvatar(account: account, size: 26)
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
                            : '@ ${account.host}',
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
                Icon(Icons.chevron_right, size: 16, color: DeckPalette.faint),
              ],
            ),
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
      child: Material(
        color: selected
            ? DeckPalette.accent.withValues(alpha: 0.16)
            : Colors.transparent,
        borderRadius: DeckRadius.smAll,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.smAll,
          onTap: () {
            // 点看板有两个含义：选中它，并且回到看板面板。只改 id 不切面板的话，
            // 停在「我的一天」上点看板会毫无反应，看起来就像卡死在那一页。
            ref.read(panelViewProvider.notifier).state = PanelView.board;
            ref.read(deckActionsProvider).selectBoard(board.id);
            // 手机上选完看板就把抽屉收起来，别挡着列。
            ref.read(sidebarDrawerProvider.notifier).state = false;
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 16,
                  decoration: BoxDecoration(
                    color: board.uiColor,
                    borderRadius: DeckRadius.xsAll,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    board.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.body,
                      color: selected ? DeckPalette.text : DeckPalette.sub,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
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
    );
  }
}
