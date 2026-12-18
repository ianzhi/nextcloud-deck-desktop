// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_identity.dart';
import '../core/config.dart';
import '../state/login_controller.dart';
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
                    '账号',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: DeckPalette.text,
                    ),
                  ),
                  const Spacer(),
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
                '可以同时登录多台 Nextcloud 或多个用户，点一下就能切换，各账号各自记住打开的看板。',
                style: TextStyle(fontSize: 12, color: DeckPalette.sub, height: 1.5),
              ),
              if (accounts.isNotEmpty && !config.secretsSecure) ...[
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

              for (final account in accounts) ...[
                _AccountRow(
                  account: account,
                  active: account.id == settings?.active?.id,
                  onSwitch: () =>
                      ref.read(accountActionsProvider).switchAccount(account.id),
                  onRemove: () => _remove(account),
                ),
                const SizedBox(height: 8),
              ],

              if (!_adding)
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
                )
              else
                _AddAccountBlock(
                  login: _login,
                  onCancel: _cancelAdding,
                  fieldDecoration: _fieldDecoration,
                ),

              if (_login.error != null && _adding) ...[
                const SizedBox(height: 10),
                Text(
                  _login.error!,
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

/// 设置页里的「添加账号」区块：紧凑的一小段，不是首次启动那张大登录页。
class _AddAccountBlock extends StatelessWidget {
  const _AddAccountBlock({
    required this.login,
    required this.onCancel,
    required this.fieldDecoration,
  });

  final LoginController login;
  final VoidCallback onCancel;
  final InputDecoration Function(String hint) fieldDecoration;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: DeckPalette.surface.withOpacity(0.6),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: DeckPalette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('新账号', style: TextStyle(fontSize: 11.5, color: DeckPalette.faint)),
              const Spacer(),
              TextButton(
                onPressed: onCancel,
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
            controller: login.url,
            enabled: !login.waiting && !login.busy,
            style: TextStyle(fontSize: 13, color: DeckPalette.text),
            decoration: fieldDecoration('https://cloud.example.com'),
            onSubmitted: (_) => login.startBrowserLogin(),
          ),
          const SizedBox(height: 10),
          if (login.waiting)
            _WaitingRow(onReopen: login.reopenBrowser, onCancel: login.cancel)
          else
            PrimaryButton(
              label: '在浏览器中授权',
              icon: Icons.open_in_browser,
              busy: login.busy,
              onTap: login.startBrowserLogin,
            ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: login.toggleManual,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 28),
                foregroundColor: DeckPalette.sub,
                textStyle: const TextStyle(fontSize: 11.5),
              ),
              child: Text(login.manual ? '用浏览器授权' : '已有应用密码？直接填'),
            ),
          ),
          if (login.manual) ...[
            const SizedBox(height: 4),
            TextField(
              controller: login.user,
              style: TextStyle(fontSize: 13, color: DeckPalette.text),
              decoration: fieldDecoration('用户名（Nextcloud 登录名）'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: login.pass,
              obscureText: true,
              style: TextStyle(fontSize: 13, color: DeckPalette.text),
              decoration: fieldDecoration('应用密码'),
              onSubmitted: (_) => login.saveManual(),
            ),
            const SizedBox(height: 10),
            PrimaryButton(
              label: '保存并连接',
              busy: login.busy,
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
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 6),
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
                width: 11,
                height: 11,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: DeckPalette.accent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '等你在浏览器里点「授权」…',
                  style: TextStyle(fontSize: 11.5, color: DeckPalette.text),
                ),
              ),
            ],
          ),
          Row(
            children: [
              TextButton(
                onPressed: onReopen,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 26),
                  padding: EdgeInsets.zero,
                  foregroundColor: DeckPalette.accent,
                  textStyle: const TextStyle(fontSize: 11),
                ),
                child: const Text('重新打开'),
              ),
              const Spacer(),
              TextButton(
                onPressed: onCancel,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 26),
                  padding: EdgeInsets.zero,
                  foregroundColor: DeckPalette.sub,
                  textStyle: const TextStyle(fontSize: 11),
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
