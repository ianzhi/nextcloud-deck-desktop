// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'board_view.dart';
import 'login_view.dart';
import 'mobile_tabs.dart';
import 'settings_view.dart';
import 'sidebar.dart';
import 'theme.dart';
import 'widgets.dart';

/// 关掉横幅：迁移提示是一次性的，关掉后不再出现；运行期错误照旧清掉。
void _dismiss(WidgetRef ref) {
  ref.read(dataNoticeProvider.notifier).state = null;
  ref.read(panelErrorProvider.notifier).state = null;
}

/// 宽屏左右分栏；窄屏（手机）把侧栏收进抽屉，用列表按钮唤出。
class _BoardWithSidebar extends ConsumerWidget {
  const _BoardWithSidebar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= 720) {
        return const Row(
          children: [
            Sidebar(),
            VerticalDivider(width: 1),
            Expanded(child: BoardView()),
          ],
        );
      }

      final open = ref.watch(sidebarDrawerProvider);
      return Stack(
        children: [
          const BoardView(),
          if (open) ...[
            Positioned.fill(
              child: GestureDetector(
                onTap: () =>
                    ref.read(sidebarDrawerProvider.notifier).state = false,
                child: ColoredBox(color: Colors.black.withOpacity(0.45)),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Material(
                color: DeckPalette.bg,
                elevation: 12,
                child: SizedBox(
                  width: (constraints.maxWidth * 0.86).clamp(240.0, 320.0),
                  height: double.infinity,
                  child: const Sidebar(),
                ),
              ),
            ),
          ],
        ],
      );
    });
  }
}

/// 应用外壳：左边看板列表，右边当前看板；一个账号都没有时整块让给登录页。
class DeckShell extends ConsumerWidget {
  const DeckShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);
    final view = ref.watch(panelViewProvider);
    final error = ref.watch(panelErrorProvider);
    final notice = ref.watch(dataNoticeProvider);

    // 迁移警告优先显示：它关系到「账号还在不在」。
    final banner = notice ?? error;

    return Material(
      color: DeckPalette.bg,
      child: settingsAsync.when(
        loading: () => const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        error: (e, _) => EmptyHint(
          icon: Icons.error_outline,
          title: context.s.errorReadAccounts,
          detail: '$e',
        ),
        data: (settings) {
          // 一个账号都没有 → 整页登录引导；已经登录时设置页单独占据整块区域。
          if (!settings.hasAccounts) {
            return const LoginView();
          }
          return LayoutBuilder(builder: (context, constraints) {
            // 窄屏（手机）：内容区 + 底部标签栏；宽屏：维持左右分栏、无标签栏。
            final narrow = constraints.maxWidth < 720;
            final Widget body;
            if (narrow) {
              // IndexedStack 让切标签时看板保持挂着：滚动位置、正在输入的卡片
              // 都不会因为去「我的」看一眼再回来就被重建。
              body = IndexedStack(
                index: view == PanelView.settings ? 1 : 0,
                children: const [
                  _BoardWithSidebar(),
                  SettingsView(),
                ],
              );
            } else {
              body = view == PanelView.settings
                  ? const SettingsView()
                  : const _BoardWithSidebar();
            }
            return Column(
              children: [
                if (banner != null)
                  ErrorBanner(
                    message: banner,
                    onClose: () => _dismiss(ref),
                  ),
                Expanded(child: body),
                if (narrow) const DeckTabBar(),
              ],
            );
          });
        },
      ),
    );
  }
}
