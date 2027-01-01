// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/login_controller.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/features/account/login_panel.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 退出保留 / 凭证失效后重新连接某个账号。
///
/// 与「添加账号」共用 [LoginPanel]，区别是地址和用户名已预填；登录回来的
/// `baseUrl|user` 与原账号一致时走 [AccountActions.updateCredentials] 原地覆盖
/// 密码——账号 id、本地库、待发队列和 lastBoardId 都不变，重连后直接续传。
/// 若用户在浏览器里授权成了另一个账号，则作为新账号添加，不覆盖原副本。
Future<void> showReloginDialog(BuildContext context, DeckAccount account) {
  return showDeckDialog<void>(
    context: context,
    builder: (_) => _ReloginDialog(account: account),
  );
}

class _ReloginDialog extends ConsumerStatefulWidget {
  const _ReloginDialog({required this.account});

  final DeckAccount account;

  @override
  ConsumerState<_ReloginDialog> createState() => _ReloginDialogState();
}

class _ReloginDialogState extends ConsumerState<_ReloginDialog> {
  late final LoginController _login;

  DeckAccount get _account => widget.account;

  @override
  void initState() {
    super.initState();
    _login = LoginController(
      onLogin: (creds) async {
        final baseUrl = DeckClientBase.normalizeBaseUrl(creds.serverUrl);
        await _submit(
          baseUrl: baseUrl,
          username: creds.loginName,
          appPassword: creds.appPassword,
        );
      },
      onManual: ({
        required String baseUrl,
        required String username,
        required String appPassword,
      }) =>
          _submit(
        baseUrl: baseUrl,
        username: username,
        appPassword: appPassword,
      ),
    );
    // 退出保留的账号一定记得服务器地址和用户名，直接填好，用户只需授权/贴密码。
    _login.url.text = _account.baseUrl;
    _login.user.text = _account.username;
    _login.addListener(_onChanged);
  }

  Future<void> _submit({
    required String baseUrl,
    required String username,
    required String appPassword,
  }) async {
    final actions = ref.read(accountActionsProvider);
    final sameIdentity = DeckAccount.makeId(baseUrl, username) == _account.id;
    if (sameIdentity) {
      await actions.updateCredentials(
        _account.id,
        baseUrl: baseUrl,
        username: username,
        appPassword: appPassword,
      );
    } else {
      // 授权成了另一个 Nextcloud 用户：不能覆盖原账号的 id 与本地库，按新账号添加。
      await actions.addAccount(
        baseUrl: baseUrl,
        username: username,
        appPassword: appPassword,
      );
    }
    if (mounted) Navigator.of(context).pop();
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
    return DeckDialog(
      title: context.s.syncReauth,
      subtitle: _account.host.isEmpty ? _account.label : _account.host,
      icon: Icons.lock_outline,
      width: DeckDialogWidth.sm,
      maxHeightFactor: 0.9,
      onClose: () => Navigator.of(context).pop(),
      actions: [
        DeckButton(
          label: context.s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      child: SingleChildScrollView(
        child: LoginPanel(login: _login, dense: true),
      ),
    );
  }
}
