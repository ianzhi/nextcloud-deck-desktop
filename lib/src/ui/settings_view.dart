// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_identity.dart';
import '../core/config.dart';
import '../core/deck_client.dart';
import '../core/login_flow.dart';
import '../state/providers.dart';
import '../state/updater_state.dart';
import 'avatar.dart';
import 'dialogs.dart';
import 'theme.dart';
import 'widgets.dart';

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
  final TextEditingController _url = TextEditingController();
  final TextEditingController _user = TextEditingController();
  final TextEditingController _pass = TextEditingController();

  bool _busy = false;
  bool _waiting = false;
  bool _manual = false;
  bool _adding = false;
  String? _error;

  LoginFlowSession? _session;
  Timer? _poller;
  DateTime? _startedAt;
  bool _polling = false;

  static const _pollInterval = Duration(seconds: 2);
  static const _pollTimeout = Duration(minutes: 5);

  @override
  void dispose() {
    _poller?.cancel();
    _url.dispose();
    _user.dispose();
    _pass.dispose();
    super.dispose();
  }

  void _resetForm() {
    _poller?.cancel();
    _url.clear();
    _user.clear();
    _pass.clear();
    _session = null;
  }

  void _startAdding() {
    _resetForm();
    setState(() {
      _adding = true;
      _manual = false;
      _error = null;
      _waiting = false;
    });
  }

  void _cancelAdding() {
    _poller?.cancel();
    setState(() {
      _adding = false;
      _manual = false;
      _waiting = false;
      _error = null;
      _session = null;
    });
  }

  // ------------------------------------------------------------ 浏览器登录

  Future<void> _startBrowserLogin() async {
    if (_url.text.trim().isEmpty) {
      setState(() => _error = '先填服务器地址，例如 https://cloud.example.com');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final flow = NextcloudLoginFlow(serverUrl: _url.text);
      final session = await flow.start();
      final opened = await launchUrl(
        session.loginUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        throw DeckException('打不开浏览器，请手动访问：${session.loginUrl}');
      }
      if (!mounted) return;
      setState(() {
        _session = session;
        _waiting = true;
        _busy = false;
        _startedAt = DateTime.now();
      });
      _startPolling(flow, session);
    } on DeckException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  void _startPolling(NextcloudLoginFlow flow, LoginFlowSession session) {
    _poller?.cancel();
    _poller = Timer.periodic(_pollInterval, (timer) async {
      if (_polling) return;
      _polling = true;
      try {
        final startedAt = _startedAt;
        if (startedAt != null &&
            DateTime.now().difference(startedAt) > _pollTimeout) {
          timer.cancel();
          if (!mounted) return;
          setState(() {
            _waiting = false;
            _error = '授权超时，可以再点一次「用浏览器登录」。';
          });
          return;
        }
        final creds = await flow.poll(session);
        if (creds != null) {
          timer.cancel();
          await _finishLogin(creds);
        }
      } on DeckException catch (e) {
        timer.cancel();
        if (!mounted) return;
        setState(() {
          _waiting = false;
          _error = e.message;
        });
      } finally {
        _polling = false;
      }
    });
  }

  Future<void> _finishLogin(LoginFlowCredentials creds) async {
    final server = DeckClient.normalizeBaseUrl(creds.serverUrl);
    if (!mounted) return;
    setState(() {
      _waiting = false;
      _error = null;
      _busy = true;
    });
    await ref.read(accountActionsProvider).addFromLogin(creds);
    if (!mounted) return;
    _resetForm();
    setState(() {
      _busy = false;
      _adding = false;
    });
    // 登录成功后直接进看板（服务器地址用户可以回头在账号页看到）。
    ref.read(panelViewProvider.notifier).state = PanelView.board;
    debugPrint('登录完成：$server / ${creds.loginName}');
  }

  void _cancelLogin() {
    _poller?.cancel();
    setState(() {
      _waiting = false;
      _session = null;
    });
  }

  Future<void> _reopenBrowser() async {
    final session = _session;
    if (session == null) return;
    await launchUrl(session.loginUrl, mode: LaunchMode.externalApplication);
  }

  // ------------------------------------------------------------ 手动保存

  Future<void> _saveManual() async {
    final baseUrl = DeckClient.normalizeBaseUrl(_url.text);
    final username = _user.text.trim();
    final password = _pass.text;
    if (baseUrl.isEmpty || username.isEmpty || password.isEmpty) {
      setState(() => _error = '服务器地址、用户名、应用密码都要填。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    await ref.read(accountActionsProvider).addAccount(
          baseUrl: baseUrl,
          username: username,
          appPassword: password,
        );
    if (!mounted) return;
    _resetForm();
    setState(() {
      _busy = false;
      _adding = false;
      _manual = false;
    });
    ref.read(panelViewProvider.notifier).state = PanelView.board;
  }

  Future<void> _remove(DeckAccount account) async {
    final ok = await confirm(
      context,
      title: '移除账号 ${account.label}？',
      detail: '只是从这个客户端移除，Nextcloud 上的数据不受影响；需要时会重新登录。',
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
    final hasAccounts = accounts.isNotEmpty;
    final showForm = _adding || !hasAccounts;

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
                    hasAccounts ? '账号' : '连接 Nextcloud',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: DeckPalette.text,
                    ),
                  ),
                  const Spacer(),
                  if (hasAccounts)
                    TextButton(
                      onPressed: () =>
                          ref.read(panelViewProvider.notifier).state =
                              PanelView.board,
                      child: Text(
                        '返回看板',
                        style: TextStyle(fontSize: 12.5, color: DeckPalette.accent),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                hasAccounts
                    ? '可以同时登录多台 Nextcloud 或多个用户，点一下就能切换，各账号各自记住打开的看板。'
                    : '用 Deck 自己的账号登录，卡片会和网页端、手机端完全同步。',
                style: TextStyle(fontSize: 12, color: DeckPalette.sub, height: 1.5),
              ),
              if (hasAccounts && !config.secretsSecure) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: DeckPalette.surface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline,
                          size: 14, color: DeckPalette.sub),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '密码没能存进系统钥匙串：${config.secretsError ?? "钥匙串不可用"}。'
                          '当前存在本地配置里；在 Xcode 里给 Runner 选一个开发团队重新构建后，'
                          '下次启动会自动搬进钥匙串。',
                          style: TextStyle(
                              fontSize: 11.5,
                              color: DeckPalette.sub,
                              height: 1.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              if (hasAccounts) ...[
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
                if (!showForm) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _startAdding,
                      icon: const Icon(Icons.add, size: 15),
                      label: const Text('添加账号', style: TextStyle(fontSize: 12.5)),
                      style: TextButton.styleFrom(
                        foregroundColor: DeckPalette.accent,
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                    ),
                  ),
                ],
                if (showForm) const SizedBox(height: 10),
              ],

              if (showForm) ...[
                Row(
                  children: [
                    Text(
                      hasAccounts ? '添加账号' : '服务器地址',
                      style: TextStyle(fontSize: 11.5, color: DeckPalette.faint),
                    ),
                    const Spacer(),
                    if (hasAccounts)
                      TextButton(
                        onPressed: _cancelAdding,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 26),
                          padding: EdgeInsets.zero,
                          foregroundColor: DeckPalette.sub,
                          textStyle: const TextStyle(fontSize: 11.5),
                        ),
                        child: const Text('取消'),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _url,
                  style: TextStyle(fontSize: 13, color: DeckPalette.text),
                  decoration: _fieldDecoration('https://cloud.example.com'),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: DeckPalette.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: DeckPalette.border),
                  ),
                  child: Text(
                    '点下面的按钮，会在浏览器里打开 Nextcloud 授权页。登录一次并点「授权」，'
                    '应用密码由服务器直接下发——不用自己去「设置 → 安全」里创建。',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: DeckPalette.sub,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                PrimaryButton(
                  label: '用浏览器登录',
                  icon: Icons.open_in_browser,
                  onTap: _busy ? null : _startBrowserLogin,
                  busy: _busy,
                ),
                if (_waiting) ...[
                  const SizedBox(height: 12),
                  _WaitingCard(onCancel: _cancelLogin, onReopen: _reopenBrowser),
                ],
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _manual = !_manual),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 28),
                      foregroundColor: DeckPalette.sub,
                      textStyle: const TextStyle(fontSize: 11.5),
                    ),
                    child: Text(_manual ? '已有应用密码？收起' : '已有应用密码？手动填写'),
                  ),
                ),
                if (_manual) ...[
                  const SizedBox(height: 4),
                  TextField(
                    controller: _user,
                    style: TextStyle(fontSize: 13, color: DeckPalette.text),
                    decoration: _fieldDecoration('用户名（Nextcloud 登录名）'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _pass,
                    obscureText: true,
                    style: TextStyle(fontSize: 13, color: DeckPalette.text),
                    decoration: _fieldDecoration('应用密码'),
                  ),
                  const SizedBox(height: 12),
                  PrimaryButton(
                    label: '保存并连接',
                    onTap: _busy ? null : _saveManual,
                    busy: _busy,
                  ),
                ],
              ],

              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(
                  _error!,
                  style: TextStyle(fontSize: 12, color: DeckPalette.danger),
                ),
              ],

              const SizedBox(height: 26),
              Divider(color: DeckPalette.border, height: 1),
              const SizedBox(height: 18),
              Text(
                '外观',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: DeckPalette.text,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '跟随系统时会随着 macOS 的亮暗设置自动切换。',
                style:
                    TextStyle(fontSize: 11.5, color: DeckPalette.sub, height: 1.5),
              ),
              const SizedBox(height: 10),
              _ThemeModePicker(
                value: settings?.themeMode ?? DeckThemeMode.system,
                onChanged: (mode) =>
                    ref.read(accountActionsProvider).setThemeMode(mode),
              ),

              const SizedBox(height: 26),
              Divider(color: DeckPalette.border, height: 1),
              const SizedBox(height: 18),
              const _UpdateSection(),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12.5, color: DeckPalette.faint),
        filled: true,
        fillColor: DeckPalette.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
      );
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
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: active
            ? DeckPalette.accent.withOpacity(0.10)
            : DeckPalette.surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: active
              ? DeckPalette.accent.withOpacity(0.45)
              : DeckPalette.border,
        ),
      ),
      child: Row(
        children: [
          AccountAvatar(account: account, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        account.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: DeckPalette.text,
                        ),
                      ),
                    ),
                    if (active) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: DeckPalette.accent.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '当前',
                          style: TextStyle(fontSize: 10, color: DeckPalette.accent),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${account.username} @ ${account.host}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: DeckPalette.sub),
                ),
              ],
            ),
          ),
          if (!active)
            TextButton(
              onPressed: onSwitch,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 28),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                foregroundColor: DeckPalette.accent,
                textStyle: const TextStyle(fontSize: 11.5),
              ),
              child: const Text('切换'),
            ),
          IconBtn(
            icon: Icons.delete_outline,
            tooltip: '移除账号',
            onTap: onRemove,
          ),
        ],
      ),
    );
  }
}

class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.onCancel, required this.onReopen});

  final VoidCallback onCancel;
  final VoidCallback onReopen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: DeckPalette.accent.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: DeckPalette.accent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '等你在浏览器里点「授权」…',
                  style: TextStyle(fontSize: 12, color: DeckPalette.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '授权页没弹出来？点下面的「重新打开」。授权完成后这里会自动消失。',
            style: TextStyle(fontSize: 11, color: DeckPalette.faint, height: 1.4),
          ),
          Row(
            children: [
              TextButton(
                onPressed: onReopen,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  padding: EdgeInsets.zero,
                  foregroundColor: DeckPalette.accent,
                  textStyle: const TextStyle(fontSize: 11.5),
                ),
                child: const Text('重新打开授权页'),
              ),
              const Spacer(),
              TextButton(
                onPressed: onCancel,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  padding: EdgeInsets.zero,
                  foregroundColor: DeckPalette.sub,
                  textStyle: const TextStyle(fontSize: 11.5),
                ),
                child: const Text('取消'),
              ),
            ],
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
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: DeckPalette.border),
      ),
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
                    borderRadius: BorderRadius.circular(6),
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
                        mode.label,
                        style: TextStyle(
                          fontSize: 12,
                          color: mode == value
                              ? DeckPalette.accent
                              : DeckPalette.sub,
                          fontWeight: mode == value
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
              '关于',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: DeckPalette.text,
              ),
            ),
            const Spacer(),
            Text(
              '$appName $appVersion',
              style: TextStyle(fontSize: 11.5, color: DeckPalette.faint),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // —— 状态文案 ——
        Text(
          switch (state.stage) {
            UpdateStage.checking => '正在检查更新…',
            UpdateStage.upToDate => '已是最新版本。',
            UpdateStage.available =>
              '有新版本 ${state.release?.version}（${state.release?.sizeText ?? ''}）。',
            UpdateStage.downloading =>
              '正在下载 ${(state.progress * 100).round()}%',
            UpdateStage.installing => '正在安装，应用会重启…',
            UpdateStage.failed => state.error ?? '更新失败。',
            UpdateStage.idle => '上次检查：${_lastCheckedText(state.lastChecked)}',
          },
          style: TextStyle(
            fontSize: 11.5,
            color: state.stage == UpdateStage.failed
                ? DeckPalette.danger
                : DeckPalette.sub,
            height: 1.5,
          ),
        ),

        if (state.stage == UpdateStage.downloading) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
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
            borderRadius: BorderRadius.circular(3),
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
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: DeckPalette.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: DeckPalette.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'v${state.release!.version} 的改动',
                  style: TextStyle(
                    fontSize: 11.5,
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
                    fontSize: 11,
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
              PrimaryButton(
                label: '下载并安装',
                icon: Icons.system_update_alt,
                onTap: () => controller.install(),
              )
            else if (state.stage == UpdateStage.downloading)
              TextButton(
                onPressed: controller.cancel,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  foregroundColor: DeckPalette.sub,
                  textStyle: const TextStyle(fontSize: 12),
                ),
                child: const Text('取消'),
              )
            else
              TextButton.icon(
                onPressed: state.busy ? null : () => controller.checkManually(),
                icon: const Icon(Icons.refresh, size: 15),
                label: const Text('检查更新', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  foregroundColor: DeckPalette.accent,
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
              ),
            const Spacer(),
            TextButton(
              onPressed: () => launchUrl(
                Uri.parse(
                    'https://github.com/ianzhi/nextcloud-deck-desktop/releases'),
                mode: LaunchMode.externalApplication,
              ),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                foregroundColor: DeckPalette.faint,
                textStyle: const TextStyle(fontSize: 11.5),
              ),
              child: const Text('所有版本'),
            ),
          ],
        ),
        Text(
          '自动更新会从 GitHub Releases 下载 dmg，核对 sha256 后替换当前应用并重启。',
          style: TextStyle(fontSize: 10.5, color: DeckPalette.faint, height: 1.5),
        ),
      ],
    );
  }

  static String _lastCheckedText(DateTime? at) {
    if (at == null) return '还没检查过';
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    return '${diff.inDays} 天前';
  }

  /// Release 正文是 Markdown，这里只取纯文本的前几行，不引一个 Markdown 渲染器。
  static String _excerpt(String notes) {
    final lines = notes
        .split('\n')
        .map((l) => l.replaceAll(RegExp(r'^[#>*\-+\s]+'), '').trim())
        .where((l) => l.isNotEmpty && !l.startsWith('**Deck Desktop'))
        .take(8)
        .toList();
    return lines.isEmpty ? '（这个版本没有写更新说明）' : lines.join('\n');
  }
}
