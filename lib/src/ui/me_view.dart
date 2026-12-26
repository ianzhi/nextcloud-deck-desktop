// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_identity.dart';
import '../core/third_party.dart';
import '../core/config.dart';
import '../core/platform.dart';
import '../i18n/strings_scope.dart';
import '../state/login_controller.dart';
import '../core/unread_comments.dart';
import '../state/providers.dart';
import 'avatar.dart';
import 'dialogs.dart';
import 'feedback_page.dart';
import 'settings_view.dart'
    show
        AccentPicker,
        AccountRow,
        AddAccountBlock,
        LanguagePicker,
        TextSizePicker,
        ThemeModePicker,
        UpdateSection;
import 'mobile_title_bar.dart';
import 'notifications_settings_page.dart';
import 'card_detail.dart';
import 'theme.dart';
import 'third_party_page.dart';
import 'widgets.dart';
import 'design/components.dart';

/// 「我的」：窄屏上的一级页面。
///
/// 它本身不做设置，只放入口——账号、同步、外观、语言、关于，每一项点进去是
/// 单独一页。桌面上这些仍然是同一张设置页（左侧栏常驻，没有这个目的地）。
class MeView extends ConsumerWidget {
  const MeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final account = ref.watch(activeAccountProvider);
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
    final badgeLabel = switch (settings?.badgeStyle ?? DeckBadgeStyle.number) {
      DeckBadgeStyle.number => context.s.badgeStyleNumber,
      DeckBadgeStyle.dot => context.s.badgeStyleDot,
      DeckBadgeStyle.none => context.s.badgeStyleNone,
    };
    final notificationDetail = [
      if (settings?.dueReminders ?? true) context.s.remindersSection,
      if (settings?.serverNotifications ?? true)
        context.s.serverNotificationsEnabled,
      badgeLabel,
    ].join(' · ');
    // 未读评论在缓存里就能算，不用等网络；还没同步过就显示「—」。
    final unreadHits = ref.watch(unreadCommentsProvider).valueOrNull;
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
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              _AccountHeader(account: account),
              const SizedBox(height: 18),
              // 第一组：消息怎么来。未读评论和同步是同一类事——
              // 数据什么时候下来、有哪些没看。
              _CellGroup(
                children: [
                  _MeCell(
                    icon: Icons.mark_chat_unread_outlined,
                    title: context.s.unreadCommentsTitle,
                    chevron: true,
                    detail: unreadDetail,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(builder: (_) => const MeUnreadPage()),
                    ),
                  ),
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
      ],
    );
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

/// 顶部账号卡：头像 + 显示名 + 用户@服务器，点进账号管理。
class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.account});

  final DeckAccount? account;

  @override
  Widget build(BuildContext context) {
    final current = account;
    return DeckSurface(
      radius: DeckRadius.lg,
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, DeckSpace.xxl, DeckSpace.xl, DeckSpace.xxl),
      onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => const MeAccountsPage(),
      )),
      child: Row(
        children: [
          if (current != null)
            AccountAvatar(account: current, size: 42)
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
                const SizedBox(height: DeckSpace.xxs),
                Text(
                  current == null ? context.s.tapToConnect : current.host,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DeckText.caption(color: DeckPalette.faint),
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
            if (i > 0)
              Divider(height: 1, thickness: 1, color: DeckPalette.border),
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
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 账号管理：切换、删除、添加（浏览器授权为主，手动应用密码兜底）。
class MeAccountsPage extends ConsumerStatefulWidget {
  const MeAccountsPage({super.key, this.startAdding = false});

  /// 从「添加账号…」进来时直接展开表单。
  final bool startAdding;

  @override
  ConsumerState<MeAccountsPage> createState() => _MeAccountsPageState();
}

class _MeAccountsPageState extends ConsumerState<MeAccountsPage> {
  late final LoginController _login = LoginController(
    onLogin: (creds) async {
      await ref.read(accountActionsProvider).addFromLogin(creds);
      if (!mounted) return;
      setState(() => _adding = false);
    },
    onManual: ({
      required String baseUrl,
      required String username,
      required String appPassword,
    }) async {
      await ref.read(accountActionsProvider).addAccount(
            baseUrl: baseUrl,
            username: username,
            appPassword: appPassword,
          );
      if (!mounted) return;
      setState(() => _adding = false);
    },
  );

  late bool _adding = widget.startAdding;

  @override
  void initState() {
    super.initState();
    _login.addListener(_onChanged);
  }

  @override
  void dispose() {
    _login.removeListener(_onChanged);
    _login.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _startAdding() {
    _login.reset();
    setState(() => _adding = true);
  }

  void _cancelAdding() {
    _login.reset();
    setState(() => _adding = false);
  }

  Future<void> _remove(DeckAccount account) async {
    final ok = await confirm(
      context,
      title: context.s.removeAccountTitle(account.label),
      detail: context.s.removeAccountDetail,
      danger: true,
    );
    if (!ok) return;
    await ref.read(accountActionsProvider).removeAccount(account.id);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final accounts = settings?.accounts ?? const <DeckAccount>[];

    return _MePage(
      title: context.s.accounts,
      children: [
        for (final account in accounts) ...[
          AccountRow(
            account: account,
            active: account.id == settings?.active?.id,
            onSwitch: () =>
                ref.read(accountActionsProvider).switchAccount(account.id),
            onRemove: () => _remove(account),
          ),
          const SizedBox(height: 8),
        ],
        if (_adding) ...[
          const SizedBox(height: 4),
          AddAccountBlock(login: _login, onCancel: _cancelAdding),
          if (_login.error != null) ...[
            const SizedBox(height: 10),
            Text(
              _login.error!,
              style:
                  TextStyle(fontSize: DeckType.body, color: DeckPalette.danger),
            ),
          ],
        ] else
          Align(
            alignment: Alignment.centerLeft,
            child: DeckButton(
              label: context.s.addAccount,
              icon: Icons.add,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: _startAdding,
            ),
          ),
        const SizedBox(height: 14),
        Text(
          context.s.settingsIntro,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.5),
        ),
      ],
    );
  }
}

/// 同步：状态 + 立即同步。
/// 未读评论页：列出有未读评论的卡，按未读条数从多到少，点开进卡片详情。
class MeUnreadPage extends ConsumerWidget {
  const MeUnreadPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(unreadCommentsProvider);
    final hits = async.valueOrNull ?? const <UnreadCommentHit>[];

    if (async.isLoading && hits.isEmpty) {
      return _MePage(
        title: context.s.unreadCommentsTitle,
        children: [
          Text(context.s.loading,
              style: DeckText.body(color: DeckPalette.faint)),
        ],
      );
    }
    if (hits.isEmpty) {
      return _MePage(
        title: context.s.unreadCommentsTitle,
        children: [
          Text(context.s.unreadCommentsEmpty,
              style: DeckText.body(color: DeckPalette.sub)),
        ],
      );
    }

    return _MePage(
      title: context.s.unreadCommentsTitle,
      children: [
        for (final hit in hits)
          Padding(
            padding: const EdgeInsets.only(bottom: DeckSpace.xs),
            child: DeckSurface(
              radius: DeckRadius.md,
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              onTap: () =>
                  showCardDetail(context, board: hit.board, card: hit.card),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(hit.card.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: DeckText.label(
                                color: DeckPalette.text,
                                weight: FontWeight.w500)),
                        const SizedBox(height: DeckSpace.xxs),
                        Text(hit.board.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DeckText.micro(color: DeckPalette.faint)),
                      ],
                    ),
                  ),
                  const SizedBox(width: DeckSpace.sm),
                  DeckTag(label: context.s.unreadCommentsBadge(hit.count)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class MeSyncPage extends ConsumerWidget {
  const MeSyncPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    final last = sync.lastSyncedAt;
    final banner = sync.banner(context.s);
    final degraded = sync.offline || sync.serverDown;
    final parts = <String>[
      if (sync.syncing) context.s.syncing,
      if (banner != null) banner,
      if (!sync.syncing)
        last == null
            ? context.s.syncNever
            : context.s.lastSync(formatRelative(last)),
      if (sync.pending > 0) context.s.pendingSync(sync.pending),
    ];

    return _MePage(
      title: context.s.syncSection,
      children: [
        DeckSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    degraded ? Icons.cloud_off_outlined : Icons.sync,
                    size: 16,
                    color: degraded ? DeckPalette.warn : DeckPalette.sub,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      parts.join(' · '),
                      style: TextStyle(
                          fontSize: DeckType.body, color: DeckPalette.text),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              DeckButton(
                label: context.s.forceSync,
                icon: Icons.sync,
                busy: sync.syncing,
                expand: true,
                onTap: () =>
                    ref.read(syncControllerProvider.notifier).syncNow(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          context.s.syncHint,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
      ],
    );
  }
}

/// 外观：跟随系统 / 亮色 / 暗色。
class MeAppearancePage extends ConsumerWidget {
  const MeAppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    return _MePage(
      title: context.s.themeSection,
      children: [
        ThemeModePicker(
          value: settings?.themeMode ?? DeckThemeMode.system,
          onChanged: (mode) =>
              ref.read(accountActionsProvider).setThemeMode(mode),
        ),
        const SizedBox(height: 12),
        Text(
          context.s.themeHint,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
        const SizedBox(height: 24),
        Text(
          context.s.accentSection,
          style: TextStyle(
            fontSize: DeckType.body,
            fontWeight: FontWeight.w600,
            color: DeckPalette.text,
          ),
        ),
        const SizedBox(height: 8),
        AccentPicker(
          value: settings?.accent ?? DeckAccent.blue,
          onChanged: (accent) =>
              ref.read(accountActionsProvider).setAccent(accent),
        ),
        const SizedBox(height: 10),
        Text(
          context.s.accentHint,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
        const SizedBox(height: 24),
        Text(
          context.s.textSizeSection,
          style: TextStyle(
            fontSize: DeckType.body,
            fontWeight: FontWeight.w600,
            color: DeckPalette.text,
          ),
        ),
        const SizedBox(height: 8),
        TextSizePicker(
          value: settings?.textSize ?? DeckTextSize.system,
          onChanged: (size) =>
              ref.read(accountActionsProvider).setTextSize(size),
        ),
        const SizedBox(height: 10),
        Text(
          context.s.textSizeHint,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
      ],
    );
  }
}

/// 语言：跟随系统 / English / 中文。
class MeLanguagePage extends ConsumerWidget {
  const MeLanguagePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    return _MePage(
      title: context.s.languageSection,
      children: [
        LanguagePicker(
          value: settings?.language ?? DeckLanguage.system,
          onChanged: (language) =>
              ref.read(accountActionsProvider).setLanguage(language),
        ),
        const SizedBox(height: 12),
        Text(
          context.s.languageHint,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
      ],
    );
  }
}

/// 关于：版本、仓库、协议；桌面版还带「检查更新」。
class MeAboutPage extends ConsumerWidget {
  const MeAboutPage({super.key});

  Future<void> _open(BuildContext context, String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(activeAccountProvider);
    final versions = ref.watch(serverVersionsProvider);
    return _MePage(
      title: context.s.aboutSection,
      children: [
        _CellGroup(
          children: [
            _MeCell(
              icon: Icons.apps,
              title: context.s.versionLabel,
              detail: '$appName $appVersion',
              onTap: () {},
            ),
            // 服务端版本：从 capabilities 拿，拿不到就写「未获取」，不硬猜。
            if (account != null) ...[
              _MeCell(
                icon: Icons.dns_outlined,
                title: 'Nextcloud',
                detail: versions.when(
                  data: (v) => v?.nextcloud ?? context.s.serverVersionUnknown,
                  loading: () => context.s.serverVersionLoading,
                  error: (_, __) => context.s.serverVersionUnknown,
                ),
                onTap: () {},
              ),
              _MeCell(
                icon: Icons.dashboard_outlined,
                title: 'Deck',
                detail: versions.when(
                  data: (v) => v?.deck ?? context.s.serverVersionUnknown,
                  loading: () => context.s.serverVersionLoading,
                  error: (_, __) => context.s.serverVersionUnknown,
                ),
                onTap: () {},
              ),
            ],
            _MeCell(
              icon: Icons.code,
              title: context.s.repoLabel,
              detail: 'GitHub',
              external: true,
              onTap: () => _open(context, appRepoUrl),
            ),
            _MeCell(
              icon: Icons.gavel_outlined,
              title: context.s.licenseLabel,
              detail: appLicense,
              // 协议原文随包分发，本地就能看，不把人推去浏览器。
              chevron: true,
              onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => const LicensesPage(),
              )),
            ),
            _MeCell(
              icon: Icons.inventory_2_outlined,
              title: context.s.thirdPartyLabel,
              detail: context.s.thirdPartyCount(thirdPartyPackages.length),
              chevron: true,
              onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => const ThirdPartyPage(),
              )),
            ),
          ],
        ),
        // 自更新只有 macOS 有完整链路；Win/Linux 的升级归包管理器，
        // 这里不摆一个只会下载 dmg 的按钮。
        if (supportsSelfUpdate) ...[
          const SizedBox(height: 22),
          const UpdateSection(),
        ],
      ],
    );
  }
}

/// 赞赏页：一张收款码，其余的都没有。
///
/// 放在「我的」而不是浮层里：它不是常用功能，不该在每次打开时出现；
/// 也不做「跳浏览器」，扫码本来就是在手机上拿另一台设备的相机做的事。
/// 图能存下来：有人习惯先存到相册再扫，或者另一半是在另一台手机上。
class MeDonatePage extends StatefulWidget {
  const MeDonatePage({super.key});

  @override
  State<MeDonatePage> createState() => _MeDonatePageState();
}

class _MeDonatePageState extends State<MeDonatePage> {
  bool _saving = false;

  /// 存图走系统「保存到…」：手机上是文件选择器的另存为，桌面上是原生保存面板。
  /// 用应用私有目录落盘的话，安卓上用户根本翻不到，等于没存。
  Future<void> _save() async {
    setState(() => _saving = true);
    // 先取好文案：后面要跨 await 用，别拿着 context 过异步间隙。
    final dialogTitle = context.s.donateSave;
    final savedText = context.s.donateSaved;
    try {
      final bytes = await rootBundle.load('assets/branding/donate.png');
      final path = await FilePicker.platform.saveFile(
        dialogTitle: dialogTitle,
        fileName: 'deck-donate-qr.png',
        type: FileType.image,
        bytes: bytes.buffer.asUint8List(),
      );
      if (!mounted) return;
      // 用户取消时返回 null，不是错误，什么都不用说。
      if (path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(savedText)),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.s.donateSaveFailed('$e'))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _MePage(
      title: context.s.donateSection,
      children: [
        DeckSurface(
          radius: DeckRadius.lg,
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
          child: Column(
            children: [
              Icon(Icons.coffee_outlined, size: 22, color: DeckPalette.accent),
              const SizedBox(height: 10),
              Text(
                context.s.donateThanks,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: DeckType.title,
                  fontWeight: FontWeight.w700,
                  color: DeckPalette.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.s.donateHint,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.sub),
              ),
              const SizedBox(height: 18),
              // 二维码要留白才扫得动，所以外框浅底、不裁圆角。
              ClipRRect(
                borderRadius: DeckRadius.mdAll,
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(6),
                  child: Image.asset(
                    'assets/branding/donate.png',
                    width: 260,
                    height: 260,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: _saving ? context.s.donatesaving : context.s.donateSave,
                icon: Icons.download_outlined,
                busy: _saving,
                dense: true,
                onTap: _saving ? null : _save,
              ),
              const SizedBox(height: 14),
              Text(
                context.s.donateFooter,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: DeckType.micro, color: DeckPalette.faint),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
