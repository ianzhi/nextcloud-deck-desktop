// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/login_controller.dart';
import '../state/providers.dart';
import 'theme.dart';
import 'widgets.dart';

/// 首次启动的登录页：整页的欢迎界面，只有「连一台 Nextcloud」这一件事。
///
/// 跟设置页里的「添加账号」刻意分开写：这里是一次性的引导，
/// 布局、文案、失败提示都围绕「第一次用」；设置页是账号列表旁边的补充操作。
class LoginView extends ConsumerStatefulWidget {
  const LoginView({super.key});

  @override
  ConsumerState<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends ConsumerState<LoginView> {
  late final LoginController _login = LoginController(
    onLogin: (creds) async {
      await ref.read(accountActionsProvider).addFromLogin(creds);
      if (!mounted) return;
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
      ref.read(panelViewProvider.notifier).state = PanelView.board;
    },
  );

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

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DeckPalette.bg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 360),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _Brand(),
                        const SizedBox(height: 26),
                        Text(
                          '连接你的 Nextcloud',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: DeckPalette.text,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '登录一次就行。之后看板、卡片、评论都在这个客户端里，'
                          '和网页端、手机端保持同步。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.6,
                            color: DeckPalette.sub,
                          ),
                        ),
                        const SizedBox(height: 22),
                        TextField(
                          controller: _login.url,
                          enabled: !_login.waiting && !_login.busy,
                          textAlign: TextAlign.center,
                          onSubmitted: (_) => _login.startBrowserLogin(),
                          style: TextStyle(fontSize: 13, color: DeckPalette.text),
                          decoration: _field('https://cloud.example.com'),
                        ),
                        const SizedBox(height: 12),
                        if (_login.waiting)
                          _WaitingForBrowser(
                            onReopen: _login.reopenBrowser,
                            onCancel: _login.cancel,
                          )
                        else
                          PrimaryButton(
                            label: '在浏览器中登录',
                            icon: Icons.open_in_browser,
                            busy: _login.busy,
                            onTap: _login.startBrowserLogin,
                          ),
                        if (_login.error != null) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: DeckPalette.danger.withOpacity(0.10),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(Icons.error_outline,
                                    size: 14, color: DeckPalette.danger),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _login.error!,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.5,
                                      color: DeckPalette.text,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        _ManualFallback(login: _login),
                        const SizedBox(height: 24),
                        Text(
                          '密码在 Nextcloud 网站里输入，客户端只保存服务器下发的应用密码。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10.5,
                            height: 1.5,
                            color: DeckPalette.faint,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  InputDecoration _field(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12.5, color: DeckPalette.faint),
        filled: true,
        fillColor: DeckPalette.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: DeckPalette.accent.withOpacity(0.6)),
        ),
      );
}

/// 图标 + 名字。
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: DeckPalette.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: DeckPalette.border),
          ),
          child: Image.asset(
            'assets/branding/logo.png',
            width: 56,
            height: 56,
            filterQuality: FilterQuality.high,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Deck Desktop',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
            color: DeckPalette.text,
          ),
        ),
      ],
    );
  }
}

/// 浏览器已经打开、等授权的状态。
class _WaitingForBrowser extends StatelessWidget {
  const _WaitingForBrowser({required this.onReopen, required this.onCancel});

  final VoidCallback onReopen;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: BorderRadius.circular(10),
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
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  '在浏览器里点「授权」',
                  style: TextStyle(fontSize: 12.5, color: DeckPalette.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '授权完成后这个窗口会自动跳到看板。浏览器没弹出来就点「重新打开」。',
            style: TextStyle(fontSize: 11, height: 1.5, color: DeckPalette.faint),
          ),
          Row(
            children: [
              TextButton(
                onPressed: onReopen,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 30),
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
                  minimumSize: const Size(0, 30),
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

/// 兜底：服务器管理员已经把应用密码给了你。
class _ManualFallback extends StatelessWidget {
  const _ManualFallback({required this.login});

  final LoginController login;

  @override
  Widget build(BuildContext context) {
    if (!login.manual) {
      return Center(
        child: TextButton(
          onPressed: login.toggleManual,
          style: TextButton.styleFrom(
            foregroundColor: DeckPalette.sub,
            minimumSize: const Size(0, 28),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            textStyle: const TextStyle(fontSize: 11.5),
          ),
          child: const Text('已经有应用密码？手动填写'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '手动填写',
              style: TextStyle(fontSize: 11, color: DeckPalette.faint),
            ),
            const Spacer(),
            TextButton(
              onPressed: login.toggleManual,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 26),
                padding: EdgeInsets.zero,
                foregroundColor: DeckPalette.sub,
                textStyle: const TextStyle(fontSize: 11),
              ),
              child: const Text('收起'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: login.user,
          style: TextStyle(fontSize: 13, color: DeckPalette.text),
          decoration: _field(context, '用户名（Nextcloud 登录名）'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: login.pass,
          obscureText: true,
          style: TextStyle(fontSize: 13, color: DeckPalette.text),
          decoration: _field(context, '应用密码'),
          onSubmitted: (_) => login.saveManual(),
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          label: '用这个密码连接',
          busy: login.busy,
          onTap: login.saveManual,
        ),
        const SizedBox(height: 8),
        Text(
          '还没填服务器地址？在最上面的输入框里填。',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10.5, color: DeckPalette.faint),
        ),
      ],
    );
  }

  InputDecoration _field(BuildContext context, String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12.5, color: DeckPalette.faint),
        filled: true,
        fillColor: DeckPalette.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: DeckPalette.accent.withOpacity(0.6)),
        ),
      );
}
