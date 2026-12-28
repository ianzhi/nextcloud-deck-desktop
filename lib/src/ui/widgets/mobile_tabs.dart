// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/design/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 窄屏（手机）底部标签栏：今天、看板、我的。
///
/// 以前只有两个——看板、我的，而「我的一天」要绕道抽屉点两次才到，手机上
/// 一天里最高频的那一屏反而藏在最深处。三个入口后：今天（到期汇总）、看板
/// （工作区）、我的（账号与设置）。看板列表仍不占入口，它属于「看板」内部
/// 的导航：点标题栏上的看板名从底部弹出切换层。
///
/// 宽屏不显示这条栏，左侧栏一直摊开。
class DeckTabBar extends ConsumerWidget {
  const DeckTabBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(panelViewProvider);

    void go(PanelView next) {
      if (next == view) return;
      ref.read(panelViewProvider.notifier).state = next;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        border: Border(top: BorderSide(color: DeckPalette.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              _TabItem(
                icon: Icons.today_outlined,
                activeIcon: Icons.today,
                label: context.s.tabToday,
                // 通知与回收站都是从「今天」这一片进去的（抽屉里那两条），
                // 停在这两屏时也把「今天」点上，免得标签栏四条都不亮。
                selected: const {
                  PanelView.myDay,
                  PanelView.notifications,
                  PanelView.trash,
                }.contains(view),
                onTap: () => go(PanelView.myDay),
              ),
              _TabItem(
                icon: Icons.view_kanban_outlined,
                activeIcon: Icons.view_kanban,
                label: context.s.tabBoard,
                selected: view == PanelView.board,
                onTap: () => go(PanelView.board),
              ),
              _TabItem(
                icon: Icons.person_outline,
                activeIcon: Icons.person,
                label: context.s.tabMe,
                // 设置及其二级页（关于/第三方/日志/个人资料）都算「我的」。
                selected: const {
                  PanelView.settings,
                  PanelView.licenses,
                  PanelView.thirdParty,
                  PanelView.logs,
                  PanelView.profile,
                }.contains(view),
                onTap: () => go(PanelView.settings),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? DeckPalette.accent : DeckPalette.faint;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(selected ? activeIcon : icon, size: 22, color: color),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.1,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
