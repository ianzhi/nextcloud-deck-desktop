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
import '../state/updater_state.dart';
import 'avatar.dart';
import 'dialogs.dart';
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
    // 密码到底进了钥匙串还是只能退回本地，直接问配置层。
    final config = ref.read(configStoreProvider);
    final accounts = settings?.accounts ?? const <DeckAccount>[];

    // 从账号菜单点「添加账号…」进来时，直接把表单展开。
    if (ref.watch(addAccountRequestProvider) && !_adding) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(addAccountRequestProvider.notifier).state = false;
        _startAdding();
      });
    }

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 26),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    context.s.accounts,
                    style: TextStyle(
                      fontSize: DeckType.title,
                      fontWeight: FontWeight.w700,
                      color: DeckPalette.text,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => ref
                        .read(panelViewProvider.notifier)
                        .state = PanelView.board,
                    child: Text(
                      context.s.backToBoard,
                      style: TextStyle(
                          fontSize: DeckType.body, color: DeckPalette.accent),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                context.s.settingsIntro,
                style: TextStyle(
                    fontSize: DeckType.body,
                    color: DeckPalette.sub,
                    height: 1.5),
              ),
              if (accounts.isNotEmpty && !config.secretsSecure) ...[
                const SizedBox(height: 10),
                DeckSurface(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  borderColor: Colors.transparent,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline,
                          size: 14, color: DeckPalette.sub),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${context.s.secretsNotStored}：'
                          '${config.secretsError ?? context.s.keychainUnavailable}。'
                          '${context.s.secretsFallbackHint}'
                          '${context.s.secretsFallbackNext}',
                          style: TextStyle(
                              fontSize: DeckType.caption,
                              color: DeckPalette.sub,
                              height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              for (final account in accounts) ...[
                _AccountRow(
                  account: account,
                  active: account.id == settings?.active?.id,
                  onSwitch: () => ref
                      .read(accountActionsProvider)
                      .switchAccount(account.id),
                  onRemove: () => _remove(account),
                ),
                const SizedBox(height: 8),
              ],
              if (!_adding)
                Align(
                  alignment: Alignment.centerLeft,
                  child: DeckButton(
                    label: context.s.addAccount,
                    icon: Icons.add,
                    kind: DeckButtonKind.ghost,
                    dense: true,
                    onTap: _startAdding,
                  ),
                )
              else
                _AddAccountBlock(login: _login, onCancel: _cancelAdding),
              if (_login.error != null && _adding) ...[
                const SizedBox(height: 10),
                Text(
                  _login.error!,
                  style: TextStyle(
                      fontSize: DeckType.body, color: DeckPalette.danger),
                ),
              ],
              const DeckDivider(),
              DeckSection(
                title: context.s.themeSection,
                description: context.s.themeHint,
                children: [
                  _ThemeModePicker(
                    value: settings?.themeMode ?? DeckThemeMode.system,
                    onChanged: (mode) =>
                        ref.read(accountActionsProvider).setThemeMode(mode),
                  ),
                ],
              ),
              DeckSection(
                title: context.s.languageSection,
                description: context.s.languageHint,
                children: [
                  _LanguagePicker(
                    value: settings?.language ?? DeckLanguage.system,
                    onChanged: (language) =>
                        ref.read(accountActionsProvider).setLanguage(language),
                  ),
                ],
              ),
              const _UpdateSection(),
            ],
          ),
        ),
      ),
    );
  }
}

/// 账号列表里的一行：头像、显示名、用户@服务器、当前标记 / 切换、删除。
class _AccountRow extends StatelessWidget {
  const _AccountRow({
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
class _AddAccountBlock extends StatelessWidget {
  const _AddAccountBlock({required this.login, required this.onCancel});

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
class _LanguagePicker extends StatelessWidget {
  const _LanguagePicker({required this.value, required this.onChanged});

  final DeckLanguage value;
  final ValueChanged<DeckLanguage> onChanged;

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final language in DeckLanguage.values)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(language),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: language == value
                        ? DeckPalette.accent.withOpacity(0.16)
                        : Colors.transparent,
                    borderRadius: DeckRadius.smAll,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        switch (language) {
                          DeckLanguage.system => Icons.translate,
                          DeckLanguage.en => Icons.language,
                          DeckLanguage.zh => Icons.language,
                        },
                        size: 14,
                        color: language == value
                            ? DeckPalette.accent
                            : DeckPalette.sub,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        switch (language) {
                          DeckLanguage.system => context.s.languageSystem,
                          DeckLanguage.en => context.s.languageEnglish,
                          DeckLanguage.zh => context.s.languageChinese,
                        },
                        style: TextStyle(
                          fontSize: DeckType.body,
                          color: language == value
                              ? DeckPalette.accent
                              : DeckPalette.sub,
                          fontWeight: language == value
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 三选一的外观开关：跟随系统 / 亮色 / 暗色。
class _ThemeModePicker extends StatelessWidget {
  const _ThemeModePicker({required this.value, required this.onChanged});

  final DeckThemeMode value;
  final ValueChanged<DeckThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final mode in DeckThemeMode.values)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(mode),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: mode == value
                        ? DeckPalette.accent.withOpacity(0.16)
                        : Colors.transparent,
                    borderRadius: DeckRadius.smAll,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        switch (mode) {
                          DeckThemeMode.system => Icons.brightness_auto,
                          DeckThemeMode.light => Icons.light_mode_outlined,
                          DeckThemeMode.dark => Icons.dark_mode_outlined,
                        },
                        size: 14,
                        color: mode == value
                            ? DeckPalette.accent
                            : DeckPalette.sub,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        switch (mode) {
                          DeckThemeMode.system => context.s.themeSystem,
                          DeckThemeMode.light => context.s.themeLight,
                          DeckThemeMode.dark => context.s.themeDark,
                        },
                        style: TextStyle(
                          fontSize: DeckType.body,
                          color: mode == value
                              ? DeckPalette.accent
                              : DeckPalette.sub,
                          fontWeight:
                              mode == value ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 设置页最下面那块：当前版本、检查更新、下载安装。
///
/// 换包要退出应用，所以永远不偷偷下载；查到新版本只把状态标出来。
class _UpdateSection extends ConsumerWidget {
  const _UpdateSection();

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
