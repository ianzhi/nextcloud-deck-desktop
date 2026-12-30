// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/login_controller.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/local_space_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/login_panel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 首次启动的登录页：整页的欢迎界面，只有「连一台 Nextcloud」这一件事。
///
/// 表单本体是 [LoginPanel]，跟桌面端「添加账号」弹窗、窄屏「我的 → 账号」页
/// 共用同一份——只有一个地方定义「怎么登录」，三处才可能真的一致。这里只
/// 负责首次启动的外壳：品牌头、欢迎语、居中一列 360。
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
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
                        LoginPanel(login: _login),
                        const SizedBox(height: 14),
                        TextButton(
                          onPressed: () =>
                              showCreateLocalSpaceDialog(context),
                          style: TextButton.styleFrom(
                            foregroundColor: DeckPalette.accent,
                            textStyle: const TextStyle(
                              fontSize: DeckType.body,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: Text(context.s.localSpaceEntry),
                        ),
                        Text(
                          context.s.localSpaceEntrySub,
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
