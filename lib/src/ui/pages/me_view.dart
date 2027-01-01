// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/platform.dart';
import 'package:flutter_nc_deck/src/core/third_party.dart';
import 'package:flutter_nc_deck/src/core/unread_comments.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/login_controller.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/donate_card.dart';
import 'package:flutter_nc_deck/src/ui/features/account/local_space_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/profile_page.dart';
import 'package:flutter_nc_deck/src/ui/features/account/user_status_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/login_panel.dart';
import 'package:flutter_nc_deck/src/ui/features/account/relogin_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/logout_keep.dart';
import 'package:flutter_nc_deck/src/ui/features/pomodoro/pomodoro_page.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_settings.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_nc_deck/src/ui/pages/feedback_page.dart';
import 'package:flutter_nc_deck/src/ui/pages/notifications_settings_page.dart';
import 'package:flutter_nc_deck/src/ui/pages/settings_view.dart'
    show
        AccentPicker,
        AccountRow,
        LanguagePicker,
        TextSizePicker,
        ThemeModePicker,
        UpdateSection;
import 'package:flutter_nc_deck/src/ui/pages/third_party_page.dart';
import 'package:flutter_nc_deck/src/ui/widgets/avatar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_nc_deck/src/state/sync_controller.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';
import 'package:flutter_nc_deck/src/ui/features/sync/sync_details.dart';

part 'parts/me/me_accounts.dart';
part 'parts/me/me_pages.dart';

/// 「我的」：窄屏上的一级页面。
///
/// 它本身不做设置，只放入口——账号、同步、外观、语言、关于，每一项点进去是
/// 单独一页。桌面上这些仍然是同一张设置页（左侧栏常驻，没有这个目的地）。
class MeView extends ConsumerWidget {
  const MeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final sync = ref.watch(syncControllerProvider);

    // 账号菜单里点「添加账号…」时直接进账号页并把表单展开。
    if (ref.watch(addAccountRequestProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(addAccountRequestProvider.notifier).state = false;
        Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => const MeAccountsPage(startAdding: true),
        ));
      });
    }

    final theme = switch (settings?.themeMode ?? DeckThemeMode.system) {
      DeckThemeMode.system => context.s.themeSystem,
      DeckThemeMode.light => context.s.themeLight,
      DeckThemeMode.dark => context.s.themeDark,
    };
    // 通知这一格的副标题：一眼看到「提醒 + 提示样式」的现状。
    final caps = ref.watch(accountCapabilitiesProvider);
    final badgeLabel = switch (settings?.badgeStyle ?? DeckBadgeStyle.number) {
      DeckBadgeStyle.number => context.s.badgeStyleNumber,
      DeckBadgeStyle.dot => context.s.badgeStyleDot,
      DeckBadgeStyle.none => context.s.badgeStyleNone,
    };
    final notificationDetail = [
      if (settings?.dueReminders ?? true) context.s.remindersSection,
      if (caps.notifications && (settings?.serverNotifications ?? true))
        context.s.serverNotificationsEnabled,
      badgeLabel,
    ].join(' · ');
    // 未读评论在缓存里就能算，不用等网络；还没同步过就显示「—」。
    final unreadHits = ref.watch(unreadCommentsProvider).valueOrNull;
    // 「我的一天」这一行要显示的汇总，跟那一页读同一个 provider。
    final myDay = ref.watch(myDayProvider).valueOrNull;
    final unreadDetail = unreadHits == null
        ? '—'
        : unreadHits.isEmpty
            ? context.s.unreadCommentsEmpty
            : context.s.unreadCommentsDetail(totalUnreadComments(unreadHits));
    final language = switch (settings?.language ?? DeckLanguage.system) {
      DeckLanguage.system => context.s.languageSystem,
      DeckLanguage.en => context.s.languageEnglish,
      DeckLanguage.zh => context.s.languageChinese,
    };

    return Column(
      children: [
        MobileTitleBar(title: context.s.me),
        Expanded(
          child: DeckPageWidth(
            child: ListView(
              padding: DeckSpace.panelPage,
              children: [
                const _AccountHeader(),
                const SizedBox(height: DeckSpace.xxl),
                // 第一组：今天的事怎么来。手机上新加了「我的一天」——它以前只
                // 挂在抽屉里，从「我的」过去要先回看板、拉开抽屉、再点一次。
                // 回收站不放这：它已经搬到侧栏了，两边各一份反而乱。
                _CellGroup(
                  children: [
                    _MeCell(
                      icon: Icons.today_outlined,
                      title: context.s.myDay,
                      chevron: true,
                      // 只用缓存算出来的汇总，不额外发请求：还没同步过就是「—」。
                      detail: myDay == null
                          ? '—'
                          : context.s.myDaySummary(
                              myDay.overdue.length,
                              myDay.today.length,
                            ),
                      onTap: () => _goPanel(ref, PanelView.myDay),
                    ),
                    if (ref.watch(
                        pomodoroSettingsProvider.select((s) => s.enabled)))
                      _MeCell(
                        icon: Icons.timer_outlined,
                        title: context.s.pomoTitle,
                        chevron: true,
                        onTap: () =>
                            Navigator.of(context).push<void>(MaterialPageRoute(
                          builder: (_) => const PomodoroPage(),
                        )),
                      ),
                    // 未读评论依赖服务器协作数据，本地空间不显示。
                    if (caps.comments)
                      _MeCell(
                        icon: Icons.mark_chat_unread_outlined,
                        title: context.s.unreadCommentsTitle,
                        chevron: true,
                        detail: unreadDetail,
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                              builder: (_) => const MeUnreadPage()),
                        ),
                      ),
                    // 同步队列/手动同步只对服务器账号有意义。
                    if (caps.remoteWrites)
                      _MeCell(
                        icon: Icons.sync,
                        title: context.s.syncSection,
                        chevron: true,
                        detail: _syncDetail(context, sync),
                        onTap: () =>
                            Navigator.of(context).push<void>(MaterialPageRoute(
                          builder: (_) => const MeSyncPage(),
                        )),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                // 第二组：设置。通知、外观、语言都是纯本机偏好（通知只影响提醒，
                // 不动服务器数据），改完立刻生效，所以归一组。
                _CellGroup(
                  children: [
                    _MeCell(
                      icon: Icons.notifications_none,
                      title: context.s.notificationSettings,
                      chevron: true,
                      detail: notificationDetail,
                      onTap: () =>
                          Navigator.of(context).push<void>(MaterialPageRoute(
                        builder: (_) => const NotificationSettingsPage(),
                      )),
                    ),
                    _MeCell(
                      icon: Icons.palette_outlined,
                      title: context.s.themeSection,
                      chevron: true,
                      detail: theme,
                      onTap: () =>
                          Navigator.of(context).push<void>(MaterialPageRoute(
                        builder: (_) => const MeAppearancePage(),
                      )),
                    ),
                    _MeCell(
                      icon: Icons.translate,
                      title: context.s.languageSection,
                      chevron: true,
                      detail: language,
                      onTap: () =>
                          Navigator.of(context).push<void>(MaterialPageRoute(
                        builder: (_) => const MeLanguagePage(),
                      )),
                    ),
                    // 番茄钟设置常驻：即使功能关闭，也要留一个能重新打开的入口。
                    _MeCell(
                      icon: Icons.timer_outlined,
                      title: context.s.pomoSettingsTitle,
                      chevron: true,
                      onTap: () =>
                          Navigator.of(context).push<void>(MaterialPageRoute(
                        builder: (_) => const PomodoroPage(openSettings: true),
                      )),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // 第三组：这个应用本身——反馈、支持、版本信息。
                _CellGroup(
                  children: [
                    _MeCell(
                      icon: Icons.chat_bubble_outline,
                      title: context.s.feedbackSection,
                      chevron: true,
                      detail: context.s.feedbackChannel,
                      onTap: () => showFeedback(context),
                    ),
                    _MeCell(
                      icon: Icons.coffee_outlined,
                      title: context.s.donateSection,
                      chevron: true,
                      detail: context.s.donateDetail,
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(builder: (_) => const MeDonatePage()),
                      ),
                    ),
                    _MeCell(
                      icon: Icons.info_outline,
                      title: context.s.aboutSection,
                      chevron: true,
                      detail: 'v$appVersion',
                      onTap: () =>
                          Navigator.of(context).push<void>(MaterialPageRoute(
                        builder: (_) => const MeAboutPage(),
                      )),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 从「我的」跳到看板区的某个一级面板（我的一天、回收站）。
  ///
  /// 挂载标记在外壳监听 panelView 时统一补上，这里只管切过去。
  static void _goPanel(WidgetRef ref, PanelView panel) {
    ref.read(panelErrorProvider.notifier).state = null;
    ref.read(panelViewProvider.notifier).state = panel;
  }

  static String _syncDetail(BuildContext context, SyncState sync) {
    if (sync.syncing) return context.s.syncing;
    final banner = sync.banner(context.s);
    if (banner != null) return banner;
    if (sync.pending > 0) return context.s.pendingSync(sync.pending);
    final last = sync.lastSyncedAt;
    if (last == null) return context.s.syncNever;
    return formatRelative(last);
  }
}

/// 顶部账号卡：头像 + 显示名 + 「在线 · 状态消息」，点进个人资料页。
///
/// 状态这一行是懒的：进「我的」才拉一次 [userStatusProvider]，拉不到就只显示
/// 主机名，不挡住页面。账号管理（加号、切换、删除）在那个页的右上角挂着，
/// 不再把两件事挤在同一张卡上。
class _AccountHeader extends ConsumerWidget {
  const _AccountHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(activeAccountProvider);
    final status = ref.watch(userStatusProvider).valueOrNull;
    final current = account;

    final presence = status == null
        ? null
        : [
            presenceText(context.s, status.presence),
            if (status.hasMessage)
              '${status.icon ?? ''}${status.message}'.trim(),
          ].join(' · ');

    return DeckSurface(
      radius: DeckRadius.lg,
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, DeckSpace.xxl, DeckSpace.xl, DeckSpace.xxl),
      onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => ProfilePage(
          onManageAccounts: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => const MeAccountsPage()),
          ),
        ),
      )),
      child: Row(
        children: [
          if (current != null)
            AccountAvatar(account: current, size: 46)
          else
            Icon(Icons.cloud_off_outlined, size: 22, color: DeckPalette.faint),
          const SizedBox(width: DeckSpace.xl),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  current?.label ?? context.s.notConnected,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DeckText.title(color: DeckPalette.text)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: DeckSpace.xs),
                Row(
                  children: [
                    if (presence != null && status != null) ...[
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: presenceColor(status.presence),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: DeckSpace.sm),
                    ],
                    Expanded(
                      child: Text(
                        presence ??
                            (current == null
                                ? context.s.tapToConnect
                                : current.host),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DeckText.caption(color: DeckPalette.faint),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, size: 18, color: DeckPalette.faint),
        ],
      ),
    );
  }
}

/// 一组 cell：圆角卡片里竖排，中间一条细分隔线。
class _CellGroup extends StatelessWidget {
  const _CellGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: DeckRadius.lgAll,
        border: Border.all(color: DeckPalette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const DeckHairline(),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _MeCell extends StatelessWidget {
  const _MeCell({
    required this.icon,
    required this.title,
    required this.onTap,
    this.detail,
    this.chevron = false,
    this.external = false,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback onTap;

  /// 只有真的会进下一级（推路由）的格子才画右箭头。
  /// 弹窗、开关、纯展示的格子画箭头会骗人去点，点了却什么都没有。
  final bool chevron;

  /// 跳到应用外面（浏览器）：用「在新窗口打开」而不是箭头，
  /// 免得和"进下一级"混淆。
  final bool external;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: DeckCursor.click,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            DeckSpace.xxl, DeckSpace.xxl, DeckSpace.xl, DeckSpace.xxl),
        child: Row(
          children: [
            Icon(icon, size: 18, color: DeckPalette.sub),
            const SizedBox(width: DeckSpace.xl),
            // 标题优先：英文界面里右侧摘要比标题还长，不限制它会把标题挤成
            // 「Not…」。标题能换到两行，摘要最多占三成宽。
            Expanded(
              flex: 3,
              child: Text(
                title,
                maxLines: 2,
                style: DeckText.label(color: DeckPalette.text),
              ),
            ),
            if (detail != null) ...[
              const SizedBox(width: DeckSpace.lg),
              // 右侧摘要必须贴着箭头右对齐：只写 textAlign 不够——
              // 松约束下 Text 的盒子就是文字本身宽度，文字会飘在标题后面。
              Expanded(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    detail!,
                    maxLines: 1,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: DeckText.caption(color: DeckPalette.faint),
                  ),
                ),
              ),
            ],
            if (chevron || external) ...[
              const SizedBox(width: DeckSpace.xs),
              Icon(
                external ? Icons.open_in_new : Icons.chevron_right,
                size: external ? 15 : 18,
                color: DeckPalette.faint,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 二级页的公共骨架：左上返回 + 标题 + 可滚动内容。
class _MePage extends StatelessWidget {
  const _MePage({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MobileTitleBar(
            title: title,
            leading: TitleBarAction(
              icon: Icons.arrow_back,
              tooltip: context.s.close,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: DeckPageWidth(
                child: ListView(
                  padding: DeckSpace.panelPage,
                  children: children,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
