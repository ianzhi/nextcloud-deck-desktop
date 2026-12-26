// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/design/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 窄屏（手机）底部标签栏：一级入口只有两个——看板、我的（账号与设置）。
///
/// 看板列表不占入口：它属于「看板」这个目的地内部的导航，仍走顶部汉堡
/// 唤出的抽屉。宽屏不显示这条栏，左侧栏一直摊开。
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
                icon: Icons.view_kanban_outlined,
                activeIcon: Icons.view_kanban,
                label: context.s.boards,
                // 「我的一天」是从看板区进去的，标签栏仍停在「看板」上。
                selected: view != PanelView.settings,
                onTap: () => go(PanelView.board),
              ),
              _TabItem(
                icon: Icons.person_outline,
                activeIcon: Icons.person,
                label: context.s.tabMe,
                selected: view == PanelView.settings,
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
