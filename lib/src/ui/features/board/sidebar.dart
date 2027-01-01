// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/platform.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/notification_inbox_state.dart';
import 'package:flutter_nc_deck/src/providers/pomodoro.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_settings.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/add_account_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/local_space_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/logout_keep.dart';
import 'package:flutter_nc_deck/src/ui/features/account/relogin_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/board/board_menu.dart';
import 'package:flutter_nc_deck/src/ui/features/board/new_board_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/search/search_sheet.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_nc_deck/src/ui/widgets/unread_badge.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

part 'parts/rail.dart';
part 'parts/account_panel.dart';
part 'parts/board_tile.dart';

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
  bool _showArchived = false;

  /// 新建看板走弹窗：名称、颜色、到期提醒、日历一次设完。
  Future<void> _create() async {
    await showNewBoardDialog(context);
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
                // 番茄钟：跨看板的专注计时，计时中条目右侧显示剩余时间。
                const _PomodoroEntry(),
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
                          ref.invalidate(boardRemoteProvider);
                        },
                      ),
                      IconBtn(
                        icon: Icons.add,
                        tooltip: context.s.newBoard,
                        onTap: _create,
                      ),
                    ],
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
