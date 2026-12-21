// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'board_view.dart';
import 'login_view.dart';
import 'me_view.dart';
import 'mobile_tabs.dart';
import 'responsive.dart';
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
      if (constraints.maxWidth >= kCompactBreakpoint) {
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
                child: ColoredBox(color: Colors.black.withOpacity(0.5)),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Material(
                color: DeckPalette.bg,
                elevation: 12,
                // 抽屉从状态栏下面开始，不然顶部「看板」标题会被刘海压住。
                child: SafeArea(
                  right: false,
                  bottom: false,
                  child: SizedBox(
                    width: (constraints.maxWidth * 0.88).clamp(260.0, 340.0),
                    height: double.infinity,
                    child: const Sidebar(width: double.infinity),
                  ),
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
    final drawerOpen = ref.watch(sidebarDrawerProvider);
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
            final narrow = constraints.maxWidth < kCompactBreakpoint;
            final Widget body;
            if (narrow) {
              // IndexedStack 让切标签时看板保持挂着：滚动位置、正在输入的卡片
              // 都不会因为去「我的」看一眼再回来就被重建。
              // 窄屏第二个标签是「我的」（入口列表），宽屏仍是完整设置页。
              body = IndexedStack(
                index: view == PanelView.settings ? 1 : 0,
                children: const [
                  _BoardWithSidebar(),
                  MeView(),
                ],
              );
            } else {
              body = view == PanelView.settings
                  ? const SettingsView()
                  : const _BoardWithSidebar();
            }

            final content = Column(
              children: [
                if (banner != null)
                  ErrorBanner(
                    message: banner,
                    onClose: () => _dismiss(ref),
                  ),
                Expanded(
                  child: narrow
                      // 状态栏 / 刘海：桌面上这里 inset 为 0，不影响布局。
                      ? SafeArea(
                          top: true,
                          bottom: false,
                          left: false,
                          right: false,
                          child: body,
                        )
                      : body,
                ),
                if (narrow) const DeckTabBar(),
              ],
            );

            if (!narrow) return content;

            // 底部标签栏是 surface 色，系统手势条那块也得跟着它，
            // 否则标签栏下面会多出一条页面底色的带子。
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: DeckPalette.surface,
                systemNavigationBarDividerColor: Colors.transparent,
                systemNavigationBarContrastEnforced: false,
              ),
              // Android / iOS 的返回键：先收抽屉，再退「我的」，最后交给系统退出。
              child: PopScope(
                canPop: !drawerOpen && view != PanelView.settings,
                onPopInvoked: (didPop) {
                  if (didPop) return;
                  if (drawerOpen) {
                    ref.read(sidebarDrawerProvider.notifier).state = false;
                    return;
                  }
                  if (view == PanelView.settings) {
                    ref.read(panelViewProvider.notifier).state = PanelView.board;
                  }
                },
                child: content,
              ),
            );
          });
        },
      ),
    );
  }
}
