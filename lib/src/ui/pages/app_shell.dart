// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:flutter_nc_deck/src/core/local_reminders.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/perf.dart';
import 'package:flutter_nc_deck/src/core/system_shell.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';
import 'package:flutter_nc_deck/src/state/notification_inbox_state.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/board/quick_add.dart';
import 'package:flutter_nc_deck/src/ui/features/board/sidebar.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_nc_deck/src/ui/features/feedback/app_toast_host.dart';
import 'package:flutter_nc_deck/src/ui/features/notifications/in_app_toast.dart';
import 'package:flutter_nc_deck/src/ui/features/search/search_sheet.dart';
import 'package:flutter_nc_deck/src/ui/features/lock/lock_screen.dart';
import 'package:flutter_nc_deck/src/providers/pomodoro.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_settings.dart';
import 'package:flutter_nc_deck/src/ui/features/pomodoro/pomodoro_page.dart';
import 'package:flutter_nc_deck/src/ui/features/pomodoro/pomo_mini_bar.dart';
import 'package:flutter_nc_deck/src/ui/features/sync/conflict_dialog.dart';
import 'package:flutter_nc_deck/src/ui/pages/board_trash_view.dart';
import 'package:flutter_nc_deck/src/ui/features/board/view/board_view.dart';
import 'package:flutter_nc_deck/src/ui/pages/login_view.dart';
import 'package:flutter_nc_deck/src/ui/features/account/logs_page.dart';
import 'package:flutter_nc_deck/src/ui/pages/me_view.dart';
import 'package:flutter_nc_deck/src/ui/pages/my_day_view.dart';
import 'package:flutter_nc_deck/src/ui/pages/notifications_view.dart';
import 'package:flutter_nc_deck/src/ui/features/account/profile_page.dart';
import 'package:flutter_nc_deck/src/ui/pages/settings_view.dart';
import 'package:flutter_nc_deck/src/ui/pages/third_party_page.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_tabs.dart';
import 'package:flutter_nc_deck/src/ui/widgets/perf_page.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 关掉横幅：迁移提示是一次性的，关掉后不再出现；运行期错误照旧清掉。
void _dismiss(WidgetRef ref) {
  ref.read(dataNoticeProvider.notifier).state = null;
  ref.read(panelErrorProvider.notifier).state = null;
}

/// 点到期提醒 → 先切到那张卡所在的看板，再把它打开。
///
/// 切换是异步的：selectBoard 之后 boardProvider 还在吐旧板（缓存是同步塞进去的），
/// 所以必须 await future 等到新板落地，否则会在这块板里找上一块板的卡。
Future<void> _openNotificationTarget(
  BuildContext context,
  WidgetRef ref,
  NotificationTarget target,
) async {
  try {
    await ref.read(deckActionsProvider).selectBoard(target.boardId);
    final board = await ref.read(boardRemoteProvider.future);
    DeckCard? card;
    for (final stack in board?.stacks ?? const <DeckStack>[]) {
      for (final c in stack.cards) {
        if (c.id == target.cardId) card = c;
      }
    }
    if (!context.mounted) return;
    if (board == null || card == null) {
      context.toastError(context.s.errorNotFound);
      return;
    }
    await showCardDetail(context, board: board, card: card);
  } catch (_) {
    // 点通知打不开卡不该报错弹窗：网络断了的下次同步会自己补上。
  }
}

/// 宽屏右栏：面板 → 页面实例。
///
/// 抽出来是为了让 `openedPanelsProvider` 里那一串面板都能用同一段代码生成，
/// 不再在 switch 里各写一遍 `_WideSplit(right: PerfPage(...))`。
Widget _widePanel(PanelView panel, VoidCallback toSettings) {
  return switch (panel) {
    PanelView.board => const BoardView(),
    PanelView.myDay => const MyDayView(),
    PanelView.notifications => const NotificationsView(),
    PanelView.trash => const BoardTrashView(),
    PanelView.settings => const SettingsView(),
    // 从设置「关于 / 第三方」进的二级面板：右栏换内容，侧栏不动，
    // 页头一条返回回到设置，行为跟其他面板一致。
    PanelView.licenses => LicensesPage(embedded: true, onBack: toSettings),
    PanelView.thirdParty => ThirdPartyPage(embedded: true, onBack: toSettings),
    PanelView.logs => LogsPage(embedded: true, onBack: toSettings),
    PanelView.profile => ProfilePage(embedded: true, onBack: toSettings),
    PanelView.pomodoro => const PomodoroPage(),
  };
}

/// 面板在 perf 日志里的名字：和窄屏写的那几个名字保持一致，
/// 这样「切到看板花了多久」在两套布局下是同一条链路。
String _panelPerfName(PanelView panel) => switch (panel) {
      PanelView.board => 'board',
      PanelView.myDay => 'myDay',
      PanelView.notifications => 'notifications',
      PanelView.trash => 'trash',
      PanelView.settings => 'settings',
      PanelView.licenses => 'licenses',
      PanelView.thirdParty => 'thirdParty',
      PanelView.logs => 'logs',
      PanelView.profile => 'profile',
      PanelView.pomodoro => 'pomodoro',
    };

/// 宽屏：左边侧栏一直钉在那儿，只换右边的内容。
///
/// 「我的一天」不是另一个应用，它是侧栏里的一项——所以侧栏不能跟着换掉，
/// 否则点进去就没有回来的路（手机上还能按返回键，桌面端没有）。
class _WideSplit extends StatelessWidget {
  const _WideSplit({required this.right});

  final Widget right;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Sidebar(),
        // 侧栏与内容区之间的竖线：跟全站分割线同一深浅。
        Container(width: 1, color: DeckPalette.divider),
        Expanded(child: right),
      ],
    );
  }
}

/// 窄屏（手机）：侧栏是抽屉，从左边滑进来盖在内容上。
///
/// 抽屉放在**所有页面之上**：看板、我的一天、我的 共用同一个抽屉，
/// 这样从任何一页点左上角的列表按钮都能唤出来，也不会同时存在两份侧栏。
class _SidebarDrawerOverlay extends ConsumerWidget {
  const _SidebarDrawerOverlay({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = ref.watch(sidebarDrawerProvider);
    return LayoutBuilder(builder: (context, constraints) {
      // 抽屉宽度按屏宽取，和原生抽屉一样从左边滑进来、滑出去。
      final width = (constraints.maxWidth * 0.88).clamp(260.0, 340.0);
      const duration = Duration(milliseconds: 240);
      const curve = Curves.easeOutCubic;

      return Stack(
        children: [
          child,
          // 遮罩跟着抽屉一起淡入淡出，收起时不再挡住内容。
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !open,
              child: AnimatedOpacity(
                opacity: open ? 1 : 0,
                duration: duration,
                curve: curve,
                child: GestureDetector(
                  onTap: () =>
                      ref.read(sidebarDrawerProvider.notifier).state = false,
                  // 遮罩本身要能吃到点击，不然点空白处收不起抽屉。
                  behavior: HitTestBehavior.opaque,
                  child: ColoredBox(color: Colors.black.withValues(alpha: 0.5)),
                ),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: duration,
            curve: curve,
            left: open ? 0 : -(width + 16),
            top: 0,
            bottom: 0,
            width: width,
            child: Material(
              color: DeckPalette.bg,
              elevation: 12,
              // 抽屉从状态栏下面开始，不然顶部「看板」标题会被刘海压住。
              child: const SafeArea(
                right: false,
                bottom: false,
                child: Sidebar(width: double.infinity),
              ),
            ),
          ),
        ],
      );
    });
  }
}

/// 应用外壳：左边看板列表，右边当前看板；一个账号都没有时整块让给登录页。
/// 把未读数落到系统图标角标上；设置关了或平台不支持就清成 0。
void _syncAppIconBadge(WidgetRef ref) {
  final enabled = ref.read(settingsProvider).valueOrNull?.appIconBadge ?? true;
  final unread = ref.read(notificationUnreadProvider);
  unawaited(
    SystemShell.instance.setAppIconBadge(enabled ? unread : 0),
  );
}

class DeckShell extends ConsumerWidget {
  const DeckShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final span = Perf.spanOnce('frame.shell');
    final built = PerfBuild.measure('app.shell', () => _build(context, ref));
    span?.end();
    return built;
  }

  Widget _build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);
    final view = ref.watch(panelViewProvider);
    final drawerOpen = ref.watch(sidebarDrawerProvider);
    final error = ref.watch(panelErrorProvider);
    final notice = ref.watch(dataNoticeProvider);
    final unsynced = ref.watch(conflictsProvider);
    // 队列里还没发出去的改动：不用用户操心，但得让他知道「不会丢」。
    final queued = ref.watch(syncControllerProvider.select((s) => s.pending));
    // 凭证失效走独立通道：它不是「这一次出错了」，而是这个账号整个不可用，
    // 所以优先级最高，也不让用户随手关掉（关了下次还是 401）。
    final signedOut = ref.watch(credentialsInvalidProvider);

    // 迁移警告优先显示：它关系到「账号还在不在」。
    final banner = notice ?? error;

    // 搜索请求（托盘菜单）→ 面板。托盘那边没有 BuildContext，只能递令牌过来。
    // 必须挂在 build 顶层：放进 LayoutBuilder 会撞「ref.listen 只能在 build 里」。
    ref.listen<int>(searchRequestProvider, (previous, next) {
      if (previous == next) return;
      if (!(ref.read(settingsProvider).valueOrNull?.hasAccounts ?? false)) {
        return;
      }
      showCardSearch(context, ref);
    });

    // 点了到期提醒（含进程被通知拉起的冷启动）→ 跳过去。
    ref.listen<NotificationTarget?>(notificationTapProvider, (previous, next) {
      if (next == null) return;
      // 立刻清空：同一个目标被界面重复消费会连开两次卡片。
      ref.read(notificationTapProvider.notifier).state = null;
      // 从通知列表点进卡片时先回看板，关掉卡片才不会又落回通知页。
      ref.read(panelViewProvider.notifier).state = PanelView.board;
      _openNotificationTarget(context, ref, next);
    });

    // 切页面 / 切看板都算一次「用户触发」：页面首帧日志要报从这一下算起的耗时。
    ref.listen<PanelView>(panelViewProvider, (previous, next) {
      if (previous != next) Perf.markNav();
      // 窄屏：切到某个懒挂的页面就顺手把它挂上并常驻。这些页面现在不止抽屉
      // 一条入口（底部标签栏、「我的」里的快捷入口），挂载标记不能只写在抽屉里。
      switch (next) {
        case PanelView.myDay:
          ref.read(myDayMountedProvider.notifier).state = true;
        case PanelView.notifications:
          ref.read(notificationsMountedProvider.notifier).state = true;
        case PanelView.trash:
          ref.read(boardTrashMountedProvider.notifier).state = true;
        default:
          break;
      }
      // 桌面右栏：这一页第一次被切到就挂上，之后一直留着（见 openedPanelsProvider）。
      if (!ref.read(openedPanelsProvider).contains(next)) {
        ref.read(openedPanelsProvider.notifier).state = {
          ...ref.read(openedPanelsProvider),
          next,
        };
      }
    });

    // 看板清单变一次（启动、刷新、同步完）就重排一次到期提醒。
    // 只在登录状态下做，否则没有 localStore 可读。
    ref.listen(boardsProvider, (previous, next) {
      if (!next.hasValue) return;
      if (!(ref.read(settingsProvider).valueOrNull?.hasAccounts ?? false)) {
        return;
      }
      ref.read(dueReminderServiceProvider).scheduleSync();
    });

    // 改外观类设置也会让 settings 变一次：只同步图标角标。通知同步的重启
    // 由 AccountActions 在切账号/改开关时显式做，不再靠这里隐式兜底——
    // 否则改个文字大小也会把长连接拆掉重建一遍。
    ref.listen(settingsProvider, (previous, next) {
      if (!next.hasValue) return;
      _syncAppIconBadge(ref);
    });

    // 未读数变了就写到系统图标上（macOS 是 Dock 的数字）。
    ref.listen<int>(notificationUnreadProvider, (previous, next) {
      if (previous == next) return;
      _syncAppIconBadge(ref);
    });
    // 首帧也要写一次，否则重启后 Dock 上还留着上次的数字。
    // 重复调用是幂等的：数值没变就是把同一个数再写一遍。
    _syncAppIconBadge(ref);

    ref.listen<int>(quickAddRequestProvider, (previous, next) {
      if (previous == next) return;
      if (!(ref.read(settingsProvider).valueOrNull?.hasAccounts ?? false)) {
        return;
      }
      showQuickAddCard(context, ref);
    });

    // 番茄结束通知被点击（含冷启动拉起）→ 打开番茄页。
    // 番茄功能被关闭后，通知点击不再打开番茄页。
    ref.listen<bool>(
      pomodoroSettingsProvider.select((s) => s.enabled),
      (previous, enabled) {
        if (enabled == false &&
            ref.read(panelViewProvider) == PanelView.pomodoro) {
          ref.read(panelViewProvider.notifier).state = PanelView.board;
        }
      },
    );

    ref.listen<int>(pomodoroOpenRequestProvider, (previous, next) {
      if (previous == next || next == 0) return;
      if (!ref.read(pomodoroSettingsProvider).enabled) return;
      if (!(ref.read(settingsProvider).valueOrNull?.hasAccounts ?? false)) {
        return;
      }
      final narrow =
          MediaQuery.sizeOf(context).width < kCompactBreakpoint;
      if (narrow) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const PomodoroPage()),
        );
      } else {
        ref.read(panelViewProvider.notifier).state = PanelView.pomodoro;
      }
    });

    return Material(
      color: DeckPalette.bg,
      // 锁屏闸门套在最外层：它一盖就盖住整个窗口（含侧栏、标签栏、横幅），
      // 而不是只在右侧内容区上贴一层。
      child: LockGate(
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
                // 两个目的地都一直挂着（滚动位置、正在输入的卡片不丢），切换时
                // 像系统底部标签栏那样淡入淡出，而不是硬切。
                final index = switch (view) {
                  PanelView.board => 0,
                  PanelView.myDay => 1,
                  PanelView.notifications => 2,
                  PanelView.trash => 3,
                  PanelView.settings => 4,
                  // 窄屏没有这两个面板：入口在「我的」里直接 push 整页，
                  // 这里只是让 switch 保持穷尽，落到「我的」上也不会出事。
                  PanelView.licenses => 4,
                  PanelView.thirdParty => 4,
                  PanelView.logs => 4,
                  PanelView.profile => 4,
                  // 番茄钟在窄屏是从「我的」push 的整页，不占底部标签；
                  // 万一面板状态被切到这里，落回「我的」。
                  PanelView.pomodoro => 4,
                };
                final myDayMounted = ref.watch(myDayMountedProvider);
                body = _SidebarDrawerOverlay(
                  child: Stack(
                    children: [
                      // 名字单独列：PerfPage 只负责量时间，页面本体保持原样。
                      for (final (i, (name, page)) in [
                        ('board', const BoardView()),
                        // 没打开过就不挂：这块一挂就会跨看板拉数据，启动时白花
                        // 一堆请求。打开过一次之后常驻，滚动位置和勾选状态不丢。
                        (
                          'myDay',
                          myDayMounted
                              ? const MyDayView()
                              : const SizedBox.shrink()
                        ),
                        (
                          'notifications',
                          ref.watch(notificationsMountedProvider)
                              ? const NotificationsView()
                              : const SizedBox.shrink()
                        ),
                        // 回收站同理：没点开过不挂，免得启动时白拉一次服务器回收站。
                        (
                          'trash',
                          ref.watch(boardTrashMountedProvider)
                              ? const BoardTrashView()
                              : const SizedBox.shrink()
                        ),
                        ('me', const MeView()),
                      ].indexed)
                        IgnorePointer(
                          ignoring: i != index,
                          child: AnimatedOpacity(
                            opacity: i == index ? 1 : 0,
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOut,
                            // 看不见的页面里的转圈动画不能一直跑：既浪费帧，
                            // 也会让测试里 pumpAndSettle 永远等不到静止。
                            child: TickerMode(
                              enabled: i == index,
                              // 常挂的页面只有可见性在变，切回来也要记一帧。
                              child: PerfPage(
                                name: name,
                                visible: i == index,
                                child: page,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              } else {
                // 二级面板的返回：回设置页。侧栏不动，只换右栏。
                void toSettings() =>
                    ref.read(panelViewProvider.notifier).state =
                        PanelView.settings;
                // 桌面右栏和窄屏同一套规矩：**点过才挂、挂上常驻**，切页只换
                // 可见性。以前是每换一页就新建实例、离开即销毁，切回看板要重走
                // 一遍首屏（实测 76~180ms），滚动位置和正在编辑的卡片也一起丢。
                // 藏起来的页面走 Offstage：不参与布局与绘制，不白占帧。
                final opened = ref.watch(openedPanelsProvider);
                body = _WideSplit(
                  right: Stack(
                    fit: StackFit.expand,
                    children: [
                      for (final panel in PanelView.values)
                        if (opened.contains(panel))
                          Offstage(
                            offstage: panel != view,
                            child: TickerMode(
                              enabled: panel == view,
                              child: PerfPage(
                                name: _panelPerfName(panel),
                                visible: panel == view,
                                child: _widePanel(panel, toSettings),
                              ),
                            ),
                          ),
                    ],
                  ),
                );
              }

              // 应用内通知浮在所有内容之上（右上角那一叠），所以套一层 Stack。
              final content = Stack(
                children: [
                  Column(
                    children: [
                      if (unsynced.isNotEmpty || queued > 0)
                        UnsyncedBar(
                          failed: unsynced.length,
                          queued: queued,
                          onOpen: () => showSyncConflicts(context, ref),
                        ),
                      if (signedOut)
                        SignedOutBanner(
                          message: context.s.authExpiredBanner,
                          onSignIn: () {
                            ref.read(panelViewProvider.notifier).state =
                                PanelView.settings;
                            ref.read(sidebarDrawerProvider.notifier).state =
                                false;
                          },
                        ),
                      if (banner != null)
                        ErrorBanner(
                          message: banner,
                          onClose: () => _dismiss(ref),
                        ),
                      Expanded(
                        // 窄屏的标题栏自己吃状态栏 inset（并铺 surface 色），这里再包
                        // 一层 SafeArea 会多出一条空白；宽屏桌面上 inset 本来就是 0。
                        child: body,
                      ),
                      // 计时中的全局悬浮条：只在窄屏底部标签上方占位出现，
                      // 空闲时自身 shrink 不占高度。
                      if (narrow) const PomoMiniBar(),
                      if (narrow) const DeckTabBar(),
                    ],
                  ),
                  const AppToastHost(),
                  const InAppToastHost(),
                ],
              );

              if (!narrow) {
                // 桌面快捷键：⌘F / Ctrl+F 打开搜索。用 Focus 包一层接键，
                // 输入框自己会拿焦点，不会和这里的兜底抢。
                return Focus(
                  autofocus: true,
                  child: CallbackShortcuts(
                    bindings: {
                      const SingleActivator(LogicalKeyboardKey.keyF,
                          meta: true): () => showCardSearch(context, ref),
                      const SingleActivator(LogicalKeyboardKey.keyF,
                          control: true): () => showCardSearch(context, ref),
                    },
                    child: content,
                  ),
                );
              }

              // 底部标签栏是 surface 色，系统手势条那块也得跟着它，
              // 否则标签栏下面会多出一条页面底色的带子。
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle(
                  statusBarColor: DeckPalette.surface,
                  statusBarIconBrightness:
                      Theme.of(context).brightness == Brightness.dark
                          ? Brightness.light
                          : Brightness.dark,
                  systemNavigationBarColor: DeckPalette.surface,
                  systemNavigationBarDividerColor: Colors.transparent,
                  systemNavigationBarContrastEnforced: false,
                ),
                // Android / iOS 的返回键：先收抽屉，再退「我的」，最后交给系统退出。
                child: PopScope(
                  canPop: !drawerOpen && view == PanelView.board,
                  onPopInvokedWithResult: (didPop, result) {
                    if (didPop) return;
                    if (drawerOpen) {
                      ref.read(sidebarDrawerProvider.notifier).state = false;
                      return;
                    }
                    if (view != PanelView.board) {
                      ref.read(panelViewProvider.notifier).state =
                          PanelView.board;
                    }
                  },
                  child: content,
                ),
              );
            });
          },
        ),
      ),
    );
  }
}
