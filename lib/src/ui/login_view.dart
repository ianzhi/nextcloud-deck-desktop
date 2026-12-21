// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/app_identity.dart';
import '../i18n/strings_scope.dart';
import '../state/login_controller.dart';
import '../state/providers.dart';
import 'mobile_title_bar.dart';
import 'responsive.dart';
import 'theme.dart';
import 'design/components.dart';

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
      child: Column(
        children: [
          // 手机上也要有一条标题栏，否则登录页从状态栏底下直接开始，很怪。
          if (isCompactWidth(context)) const MobileTitleBar(title: appName),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints:
                        BoxConstraints(minHeight: constraints.maxHeight),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 32, vertical: 40),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 360),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const _Brand(),
                              const SizedBox(height: 26),
                              Text(
                                context.s.loginTitle,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: DeckType.title,
                                  fontWeight: FontWeight.w600,
                                  color: DeckPalette.text,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                context.s.loginSubtitle,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: DeckType.body,
                                  height: 1.6,
                                  color: DeckPalette.sub,
                                ),
                              ),
                              const SizedBox(height: 22),
                              DeckField(
                                controller: _login.url,
                                enabled: !_login.waiting && !_login.busy,
                                textAlign: TextAlign.center,
                                hint: context.s.loginServerHint,
                                onSubmitted: (_) => _login.startBrowserLogin(),
                              ),
                              const SizedBox(height: 12),
                              if (_login.waiting)
                                _WaitingForBrowser(
                                  onReopen: _login.reopenBrowser,
                                  onCancel: _login.cancel,
                                )
                              else
                                DeckButton(
                                  label: context.s.loginInBrowser,
                                  icon: Icons.open_in_browser,
                                  busy: _login.busy,
                                  expand: true,
                                  onTap: _login.startBrowserLogin,
                                ),
                              if (_login.error != null) ...[
                                const SizedBox(height: 14),
                                DeckSurface(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 10),
                                  color: DeckPalette.danger.withOpacity(0.10),
                                  borderColor: Colors.transparent,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(Icons.error_outline,
                                          size: 14, color: DeckPalette.danger),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _login.error!,
                                          style: TextStyle(
                                            fontSize: DeckType.caption,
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
                                context.s.loginBrowserNote,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: DeckType.micro,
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
          ),
        ],
      ),
    );
  }
}

/// 图标 + 名字。
class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        DeckSurface(
          radius: DeckRadius.xl,
          padding: const EdgeInsets.all(DeckSpace.lg),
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
            fontSize: DeckType.headline,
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
        borderRadius: DeckRadius.lgAll,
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
                  context.s.loginWaitingTitle,
                  style: TextStyle(
                      fontSize: DeckType.body, color: DeckPalette.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            context.s.loginWaitingAuth,
            style: TextStyle(
                fontSize: DeckType.caption,
                height: 1.5,
                color: DeckPalette.faint),
          ),
          Row(
            children: [
              TextButton(
                onPressed: onReopen,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: EdgeInsets.zero,
                  foregroundColor: DeckPalette.accent,
                  textStyle: const TextStyle(fontSize: DeckType.caption),
                ),
                child: Text(context.s.loginReopen),
              ),
              const Spacer(),
              TextButton(
                onPressed: onCancel,
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: EdgeInsets.zero,
                  foregroundColor: DeckPalette.sub,
                  textStyle: const TextStyle(fontSize: DeckType.caption),
                ),
                child: Text(context.s.cancel),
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
            textStyle: const TextStyle(fontSize: DeckType.caption),
          ),
          child: Text(context.s.loginManualToggle),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              context.s.loginManualTitle,
              style: TextStyle(
                  fontSize: DeckType.caption, color: DeckPalette.faint),
            ),
            const Spacer(),
            TextButton(
              onPressed: login.toggleManual,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 26),
                padding: EdgeInsets.zero,
                foregroundColor: DeckPalette.sub,
                textStyle: const TextStyle(fontSize: DeckType.caption),
              ),
              child: Text(context.s.collapse),
            ),
          ],
        ),
        const SizedBox(height: 6),
        DeckField(
          controller: login.user,
          hint: context.s.loginUserHint,
        ),
        const SizedBox(height: DeckSpace.md),
        DeckField(
          controller: login.pass,
          hint: context.s.loginAppPassword,
          obscure: true,
          onSubmitted: (_) => login.saveManual(),
        ),
        const SizedBox(height: DeckSpace.lg),
        DeckButton(
          label: context.s.loginConnectWithPassword,
          busy: login.busy,
          expand: true,
          onTap: login.saveManual,
        ),
        const SizedBox(height: 8),
        Text(
          context.s.loginFillServerHint,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: DeckType.micro, color: DeckPalette.faint),
        ),
      ],
    );
  }
}
