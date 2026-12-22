// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_identity.dart';
import '../core/config.dart';
import '../i18n/deck_strings.dart';
import '../i18n/strings_scope.dart';
import '../state/login_controller.dart';
import '../state/providers.dart';
import '../core/feedback.dart';
import '../core/platform.dart';
import '../state/updater_state.dart';
import 'avatar.dart';
import 'dialogs.dart';
import 'feedback_page.dart';
import 'responsive.dart';
import 'theme.dart';
import 'widgets.dart';
import 'design/components.dart';

/// 账号页：已登录的账号列表（可切换 / 删除）+ 添加账号。
///
/// 添加的主路径是 Login Flow v2 —— 填服务器地址 → 浏览器授权 → 服务器直接
/// 下发应用密码，不需要用户自己去「设置 → 安全」里建密码。手动填密码只作兜底。
class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  /// 添加账号这一段用登录流程的状态机，但界面是设置页里的一小块，
  /// 跟首次启动的整页登录界面完全是两套渲染。
  late final LoginController _login = LoginController(
    onLogin: (creds) async {
      await ref.read(accountActionsProvider).addFromLogin(creds);
      if (!mounted) return;
      setState(() => _adding = false);
      ref.read(panelViewProvider.notifier).state = PanelView.board;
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
      ref.read(panelViewProvider.notifier).state = PanelView.board;
    },
  );

  /// 「添加账号」区块是否展开。
  bool _adding = false;

  @override
  void initState() {
    super.initState();
    _login.addListener(_onLoginChanged);
  }

  @override
  void dispose() {
    _login.removeListener(_onLoginChanged);
    _login.dispose();
    super.dispose();
  }

  void _onLoginChanged() {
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
    final settingsAsync = ref.watch(settingsProvider);
    ref.watch(panelViewProvider);
    final settings = settingsAsync.valueOrNull;
    final accounts = settings?.accounts ?? const <DeckAccount>[];

    // 从账号菜单点「添加账号…」进来时，直接把表单展开。
    if (ref.watch(addAccountRequestProvider) && !_adding) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(addAccountRequestProvider.notifier).state = false;
        _startAdding();
      });
    }

    // 手机上左右各留 16 就够，40 的留白会把内容挤成一条。
    final compact = isCompactWidth(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            compact ? 16 : 40, compact ? 18 : 30, compact ? 16 : 40, 30),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    context.s.settings,
                    style: TextStyle(
                      fontSize: DeckType.title,
                      fontWeight: FontWeight.w700,
                      color: DeckPalette.text,
                    ),
                  ),
                  const Spacer(),
                  // 窄屏靠底部标签栏回看板，这里再放一个「返回看板」是重复入口。
                  if (!compact)
                    DeckButton(
                      label: context.s.backToBoard,
                      icon: Icons.arrow_back,
                      kind: DeckButtonKind.ghost,
                      dense: true,
                      onTap: () => ref.read(panelViewProvider.notifier).state =
                          PanelView.board,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                context.s.settingsIntro,
                style: TextStyle(
                    fontSize: DeckType.body,
                    color: DeckPalette.sub,
                    height: 1.5),
              ),
              const SizedBox(height: 26),
              const _SyncSection(),
              DeckSection(
                title: context.s.accounts,
                trailing: _adding
                    ? null
                    : DeckButton(
                        label: context.s.addAccount,
                        icon: Icons.add,
                        kind: DeckButtonKind.ghost,
                        dense: true,
                        onTap: _startAdding,
                      ),
                gap: 26,
                children: [
                  for (final account in accounts) ...[
                    AccountRow(
                      account: account,
                      active: account.id == settings?.active?.id,
                      onSwitch: () => ref
                          .read(accountActionsProvider)
                          .switchAccount(account.id),
                      onRemove: () => _remove(account),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (accounts.isEmpty && !_adding)
                    Text(
                      context.s.settingsNoAccounts,
                      style: TextStyle(
                          fontSize: DeckType.body,
                          color: DeckPalette.faint,
                          height: 1.5),
                    ),
                  if (_adding)
                    AddAccountBlock(login: _login, onCancel: _cancelAdding),
                  if (_login.error != null && _adding) ...[
                    const SizedBox(height: 10),
                    Text(
                      _login.error!,
                      style: TextStyle(
                          fontSize: DeckType.body, color: DeckPalette.danger),
                    ),
                  ],
                ],
              ),
              DeckSection(
                title: context.s.themeSection,
                description: context.s.themeHint,
                gap: 26,
                children: [
                  ThemeModePicker(
                    value: settings?.themeMode ?? DeckThemeMode.system,
                    onChanged: (mode) =>
                        ref.read(accountActionsProvider).setThemeMode(mode),
                  ),
                ],
              ),
              DeckSection(
                title: context.s.accentSection,
                description: context.s.accentHint,
                gap: 26,
                children: [
                  AccentPicker(
                    value: settings?.accent ?? DeckAccent.blue,
                    onChanged: (accent) =>
                        ref.read(accountActionsProvider).setAccent(accent),
                  ),
                ],
              ),
              DeckSection(
                title: context.s.languageSection,
                description: context.s.languageHint,
                gap: 26,
                children: [
                  LanguagePicker(
                    value: settings?.language ?? DeckLanguage.system,
                    onChanged: (language) =>
                        ref.read(accountActionsProvider).setLanguage(language),
                  ),
                ],
              ),
              DeckSection(
                title: context.s.textSizeSection,
                description: context.s.textSizeHint,
                gap: 26,
                children: [
                  TextSizePicker(
                    value: settings?.textSize ?? DeckTextSize.system,
                    onChanged: (size) =>
                        ref.read(accountActionsProvider).setTextSize(size),
                  ),
                ],
              ),
              DeckSection(
                title: context.s.remindersSection,
                description: context.s.remindersHint,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.s.remindersEnabled,
                          style: TextStyle(
                              fontSize: DeckType.body, color: DeckPalette.text),
                        ),
                      ),
                      Switch.adaptive(
                        value: settings?.dueReminders ?? true,
                        onChanged: (enabled) async {
                          final ok = await ref
                              .read(accountActionsProvider)
                              .setDueReminders(enabled);
                          if (ok || !enabled || !context.mounted) return;
                          // 权限被拒：开关会自己弹回去，这里说清楚为什么。
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            SnackBar(content: Text(context.s.remindersDenied)),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          context.s.serverNotificationsEnabled,
                          style: TextStyle(
                              fontSize: DeckType.body, color: DeckPalette.text),
                        ),
                      ),
                      Switch.adaptive(
                        value: settings?.serverNotifications ?? true,
                        onChanged: (enabled) async {
                          final ok = await ref
                              .read(accountActionsProvider)
                              .setServerNotifications(enabled);
                          if (ok || !enabled || !context.mounted) return;
                          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                            SnackBar(content: Text(context.s.remindersDenied)),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.s.serverNotificationsHint,
                    style: TextStyle(
                        fontSize: DeckType.caption,
                        color: DeckPalette.faint,
                        height: 1.55),
                  ),
                ],
              ),
              DeckSection(
                title: context.s.feedbackSection,
                description: context.s.feedbackServerIntro,
                gap: 26,
                children: [
                  Row(
                    children: [
                      DeckButton(
                        label: context.s.feedbackSubmit,
                        icon: Icons.open_in_new,
                        dense: true,
                        onTap: () => showFeedback(context),
                      ),
                      const SizedBox(width: 10),
                      DeckButton(
                        label: context.s.feedbackExisting,
                        kind: DeckButtonKind.ghost,
                        dense: true,
                        onTap: () => launchUrl(feedbackIssuesUri(),
                            mode: LaunchMode.externalApplication),
                      ),
                    ],
                  ),
                ],
              ),
              if (isDesktopPlatform) const UpdateSection(),
            ],
          ),
        ),
      ),
    );
  }
}

/// 账号列表里的一行：头像、显示名、用户@服务器、当前标记 / 切换、删除。
class AccountRow extends StatelessWidget {
  const AccountRow({
    super.key,
    required this.account,
    required this.active,
    required this.onSwitch,
    required this.onRemove,
  });

  final DeckAccount account;
  final bool active;
  final VoidCallback onSwitch;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return DeckListTile(
      highlight: active,
      leading: AccountAvatar(account: account, size: 32),
      title: account.label,
      subtitle: '${account.username} @ ${account.host}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (active)
            DeckTag(label: context.s.currentTag)
          else
            DeckButton(
              label: context.s.switchAccount,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: onSwitch,
            ),
          IconBtn(
            icon: Icons.delete_outline,
            tooltip: context.s.removeAccount,
            onTap: onRemove,
          ),
        ],
      ),
    );
  }
}

/// 设置页里的「添加账号」区块：紧凑的一小段，不是首次启动那张大登录页。
class AddAccountBlock extends StatelessWidget {
  const AddAccountBlock({
    super.key,
    required this.login,
    required this.onCancel,
  });

  final LoginController login;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      color: DeckPalette.surface.withOpacity(0.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(context.s.newAccount,
                  style: DeckText.caption(color: DeckPalette.faint)),
              const Spacer(),
              DeckButton(
                label: context.s.cancel,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: onCancel,
              ),
            ],
          ),
          const SizedBox(height: DeckSpace.sm),
          DeckField(
            controller: login.url,
            enabled: !login.waiting && !login.busy,
            hint: 'https://cloud.example.com',
            onSubmitted: (_) => login.startBrowserLogin(),
          ),
          const SizedBox(height: DeckSpace.lg),
          if (login.waiting)
            _WaitingRow(onReopen: login.reopenBrowser, onCancel: login.cancel)
          else
            DeckButton(
              label: context.s.authorizeInBrowser,
              icon: Icons.open_in_browser,
              busy: login.busy,
              expand: true,
              onTap: login.startBrowserLogin,
            ),
          const SizedBox(height: DeckSpace.xs),
          DeckButton(
            label: login.manual
                ? context.s.authorizeWithBrowser
                : context.s.alreadyHavePassword,
            kind: DeckButtonKind.ghost,
            dense: true,
            onTap: login.toggleManual,
          ),
          if (login.manual) ...[
            const SizedBox(height: DeckSpace.xs),
            DeckField(controller: login.user, hint: context.s.loginUserHint),
            const SizedBox(height: DeckSpace.md),
            DeckField(
              controller: login.pass,
              hint: context.s.loginAppPassword,
              obscure: true,
              onSubmitted: (_) => login.saveManual(),
            ),
            const SizedBox(height: DeckSpace.lg),
            DeckButton(
              label: context.s.saveAndConnect,
              busy: login.busy,
              expand: true,
              onTap: login.saveManual,
            ),
          ],
        ],
      ),
    );
  }
}

/// 等浏览器授权时的一行提示（设置页里的紧凑版）。
class _WaitingRow extends StatelessWidget {
  const _WaitingRow({required this.onReopen, required this.onCancel});

  final VoidCallback onReopen;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 4),
      borderColor: DeckPalette.accent.withOpacity(0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: DeckPalette.accent,
                ),
              ),
              const SizedBox(width: DeckSpace.md),
              Expanded(
                child: Text(
                  context.s.authWaitingCompact,
                  style: DeckText.caption(color: DeckPalette.text),
                ),
              ),
            ],
          ),
          Row(
            children: [
              DeckButton(
                label: context.s.reopen,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: onReopen,
              ),
              const Spacer(),
              DeckButton(
                label: context.s.cancel,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: onCancel,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 三选一的语言开关：跟随系统 / English / 中文。
///
/// 语言名字用自己的语言写（English、中文），不随界面语言变，用户才能认出来。
/// 三选一的分段开关：外观与语言共用。
///
/// 指针是手型，否则 macOS 上完全看不出这是一排可以点的东西。
class _SegmentedChoice<T> extends StatelessWidget {
  const _SegmentedChoice({
    required this.values,
    required this.value,
    required this.iconOf,
    required this.labelOf,
    required this.onChanged,
  });

  final List<T> values;
  final T value;
  final IconData Function(T) iconOf;
  final String Function(BuildContext, T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final item in values)
            Expanded(
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => onChanged(item),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: item == value
                          ? DeckPalette.accent.withOpacity(0.16)
                          : Colors.transparent,
                      borderRadius: DeckRadius.smAll,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          iconOf(item),
                          size: 14,
                          color: item == value
                              ? DeckPalette.accent
                              : DeckPalette.sub,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          labelOf(context, item),
                          style: TextStyle(
                            fontSize: DeckType.body,
                            color: item == value
                                ? DeckPalette.accent
                                : DeckPalette.sub,
                            fontWeight: item == value
                                ? FontWeight.w600
                                : FontWeight.w400,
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

/// 语言：跟随系统 / English / 中文。语言名用自己的语言写，不随界面变。
class LanguagePicker extends StatelessWidget {
  const LanguagePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckLanguage value;
  final ValueChanged<DeckLanguage> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SegmentedChoice<DeckLanguage>(
      values: DeckLanguage.values,
      value: value,
      onChanged: onChanged,
      iconOf: (language) => switch (language) {
        DeckLanguage.system => Icons.translate,
        DeckLanguage.en => Icons.language,
        DeckLanguage.zh => Icons.language,
      },
      labelOf: (context, language) => switch (language) {
        DeckLanguage.system => context.s.languageSystem,
        DeckLanguage.en => context.s.languageEnglish,
        DeckLanguage.zh => context.s.languageChinese,
      },
    );
  }
}

/// 文字大小：跟随系统 / 小 / 标准 / 大 / 特大。
///
/// 五档用五个逐渐变大的「A」表示，比五个中文标签省地方，也更接近系统设置里
/// 的字号选择；选中项用强调色块标出来。
class TextSizePicker extends StatelessWidget {
  const TextSizePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckTextSize value;
  final ValueChanged<DeckTextSize> onChanged;

  static const _aSize = {
    DeckTextSize.small: 12.0,
    DeckTextSize.standard: 15.0,
    DeckTextSize.large: 18.0,
    DeckTextSize.xlarge: 21.0,
  };

  static String _label(BuildContext context, DeckTextSize size) =>
      switch (size) {
        DeckTextSize.system => context.s.textSizeSystem,
        DeckTextSize.small => context.s.textSizeSmall,
        DeckTextSize.standard => context.s.textSizeStandard,
        DeckTextSize.large => context.s.textSizeLarge,
        DeckTextSize.xlarge => context.s.textSizeXLarge,
      };

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final size in DeckTextSize.values)
            Expanded(
              child: Tooltip(
                message: _label(context, size),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Semantics(
                    selected: size == value,
                    label: _label(context, size),
                    child: GestureDetector(
                      onTap: () => onChanged(size),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        height: 38,
                        decoration: BoxDecoration(
                          color: size == value
                              ? DeckPalette.accent.withOpacity(0.16)
                              : Colors.transparent,
                          borderRadius: DeckRadius.smAll,
                        ),
                        alignment: Alignment.center,
                        child: size == DeckTextSize.system
                            ? Icon(
                                Icons.text_fields,
                                size: 16,
                                color: size == value
                                    ? DeckPalette.accent
                                    : DeckPalette.sub,
                              )
                            : Text(
                                'A',
                                style: TextStyle(
                                  fontSize: _aSize[size]! - 2,
                                  fontWeight: FontWeight.w600,
                                  color: size == value
                                      ? DeckPalette.accent
                                      : DeckPalette.sub,
                                ),
                              ),
                      ),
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

/// 外观：跟随系统 / 亮色 / 暗色。
class ThemeModePicker extends StatelessWidget {
  const ThemeModePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckThemeMode value;
  final ValueChanged<DeckThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SegmentedChoice<DeckThemeMode>(
      values: DeckThemeMode.values,
      value: value,
      onChanged: onChanged,
      iconOf: (mode) => switch (mode) {
        DeckThemeMode.system => Icons.brightness_auto,
        DeckThemeMode.light => Icons.light_mode_outlined,
        DeckThemeMode.dark => Icons.dark_mode_outlined,
      },
      labelOf: (context, mode) => switch (mode) {
        DeckThemeMode.system => context.s.themeSystem,
        DeckThemeMode.light => context.s.themeLight,
        DeckThemeMode.dark => context.s.themeDark,
      },
    );
  }
}

/// 主题色：六个强调色圆点，选中那个套一圈描边。
///
/// 只换强调色不动底色，所以这里用实色圆点而不是「预览整页」——
/// 用户一眼看到的就是按钮、链接、选中态会变成的那一支颜色。
class AccentPicker extends StatelessWidget {
  const AccentPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckAccent value;
  final ValueChanged<DeckAccent> onChanged;

  static String _label(BuildContext context, DeckAccent accent) =>
      switch (accent) {
        DeckAccent.blue => context.s.accentBlue,
        DeckAccent.teal => context.s.accentTeal,
        DeckAccent.green => context.s.accentGreen,
        DeckAccent.amber => context.s.accentAmber,
        DeckAccent.purple => context.s.accentPurple,
        DeckAccent.pink => context.s.accentPink,
      };

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final accent in DeckAccent.values)
            Tooltip(
              message: _label(context, accent),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Semantics(
                  selected: accent == value,
                  label: _label(context, accent),
                  button: true,
                  child: GestureDetector(
                    onTap: () => onChanged(accent),
                    behavior: HitTestBehavior.opaque,
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Center(
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: DeckPalette.accentColor(accent,
                                dark: DeckPalette.isDark),
                            shape: BoxShape.circle,
                            border: accent == value
                                ? Border.all(
                                    color: DeckPalette.text, width: 2)
                                : null,
                          ),
                          child: accent == value
                              ? Icon(
                                  Icons.check,
                                  size: 15,
                                  color: DeckPalette.isDark
                                      ? Colors.black.withOpacity(0.55)
                                      : Colors.white,
                                )
                              : null,
                        ),
                      ),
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

class UpdateSection extends ConsumerWidget {
  const UpdateSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.s.aboutSection,
              style: TextStyle(
                fontSize: DeckType.label,
                fontWeight: FontWeight.w600,
                color: DeckPalette.text,
              ),
            ),
            const Spacer(),
            Text(
              '$appName $appVersion',
              style: TextStyle(
                  fontSize: DeckType.caption, color: DeckPalette.faint),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // —— 状态文案 ——
        Text(
          switch (state.stage) {
            UpdateStage.checking => context.s.updateChecking,
            UpdateStage.upToDate => context.s.updateLatest,
            UpdateStage.available => context.s.updateAvailable(
                state.release?.version ?? '', state.release?.sizeText ?? ''),
            UpdateStage.downloading =>
              context.s.updateInstallPercent((state.progress * 100).round()),
            UpdateStage.installing => context.s.updateInstalling,
            UpdateStage.failed => state.error ?? context.s.updateFailedPlain,
            UpdateStage.idle =>
              context.s.lastCheckedLabel(_lastCheckedText(state.lastChecked)),
          },
          style: TextStyle(
            fontSize: DeckType.caption,
            color: state.stage == UpdateStage.failed
                ? DeckPalette.danger
                : DeckPalette.sub,
            height: 1.5,
          ),
        ),

        if (state.stage == UpdateStage.downloading) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: DeckRadius.xsAll,
            child: LinearProgressIndicator(
              value: state.progress,
              minHeight: 4,
              backgroundColor: DeckPalette.surface,
              color: DeckPalette.accent,
            ),
          ),
        ],

        if (state.stage == UpdateStage.installing) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: DeckRadius.xsAll,
            child: LinearProgressIndicator(
              minHeight: 4,
              backgroundColor: DeckPalette.surface,
              color: DeckPalette.accent,
            ),
          ),
        ],

        // —— 更新说明 ——
        if (state.release != null && state.stage == UpdateStage.available) ...[
          const SizedBox(height: 10),
          DeckSurface(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.s.updateNotes(state.release!.version),
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    fontWeight: FontWeight.w600,
                    color: DeckPalette.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _excerpt(state.release!.notes),
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: DeckPalette.sub,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 10),
        Row(
          children: [
            if (state.stage == UpdateStage.available)
              DeckButton(
                label: context.s.updateDownloadAndInstall,
                icon: Icons.system_update_alt,
                dense: true,
                onTap: () => controller.install(),
              )
            else if (state.stage == UpdateStage.downloading)
              DeckButton(
                label: context.s.cancel,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: controller.cancel,
              )
            else
              DeckButton(
                label: context.s.updateCheck,
                icon: Icons.refresh,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: state.busy ? null : () => controller.checkManually(),
              ),
            const Spacer(),
            DeckButton(
              label: context.s.updateAllVersions,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: () => launchUrl(
                Uri.parse(
                    'https://github.com/ianzhi/nextcloud-deck-desktop/releases'),
                mode: LaunchMode.externalApplication,
              ),
            ),
          ],
        ),
        Text(
          context.s.updateIntro,
          style: TextStyle(
              fontSize: DeckType.micro, color: DeckPalette.faint, height: 1.5),
        ),
      ],
    );
  }

  static String _lastCheckedText(DateTime? at) {
    final s = DeckStrings.current;
    if (at == null) return s.updateNothingChecked;
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return s.justNow;
    if (diff.inHours < 1) return s.minutesAgo(diff.inMinutes);
    if (diff.inDays < 1) return s.hoursAgo(diff.inHours);
    return s.daysAgo(diff.inDays);
  }

  /// Release 正文是 Markdown，这里只取纯文本的前几行，不引一个 Markdown 渲染器。
  static String _excerpt(String notes) {
    final lines = notes
        .split('\n')
        .map((l) => l.replaceAll(RegExp(r'^[#>*\-+\s]+'), '').trim())
        .where((l) => l.isNotEmpty && !l.startsWith('**Deck Desktop'))
        .take(8)
        .toList();
    return lines.isEmpty ? DeckStrings.current.updateNoNotes : lines.join('\n');
  }
}

/// 同步分组：显示当前同步状态，并提供「立即同步」——推本地改动、拉服务器数据。
class _SyncSection extends ConsumerWidget {
  const _SyncSection();

  static String _ago(DateTime at) {
    final s = DeckStrings.current;
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return s.justNow;
    if (diff.inMinutes < 60) return s.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return s.hoursAgo(diff.inHours);
    return s.daysAgo(diff.inDays);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    final last = sync.lastSyncedAt;

    final status = <String>[
      if (sync.syncing) context.s.syncing,
      if (sync.offline) context.s.offlineShowingCache,
      if (last != null && !sync.syncing) context.s.lastSync(_ago(last)),
      if (sync.pending > 0) context.s.pendingSync(sync.pending),
    ];
    final text = status.isEmpty ? context.s.syncNever : status.join(' · ');

    return DeckSection(
      title: context.s.syncSection,
      description: context.s.syncHint,
      gap: 26,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: DeckType.body,
                  color: DeckPalette.sub,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(width: 12),
            if (sync.syncing)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              DeckButton(
                label: context.s.syncNow,
                icon: Icons.sync,
                dense: true,
                onTap: () {
                  ref.read(panelErrorProvider.notifier).state = null;
                  ref.read(syncControllerProvider.notifier).syncNow();
                },
              ),
          ],
        ),
      ],
    );
  }
}
