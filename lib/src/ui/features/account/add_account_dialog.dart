// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/login_controller.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/login_panel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面端「添加账号」弹窗。
///
/// 设置页里的账号块按用户要求去掉了，账号切换 / 删除留在侧栏账号菜单里，
/// 但「添加」需要一个能承载浏览器授权流程的地方——窄屏是「我的 → 账号」整页，
/// 桌面端就用这个弹窗：宽 380 的卡片、标题 + 一行说明 + [LoginPanel]（和首次
/// 启动的登录页、窄屏账号页共用同一份表单）。
Future<void> showAddAccountDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (_) => const _AddAccountDialog(),
  );
}

class _AddAccountDialog extends ConsumerStatefulWidget {
  const _AddAccountDialog();

  @override
  ConsumerState<_AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends ConsumerState<_AddAccountDialog> {
  late final LoginController _login = LoginController(
    onLogin: (creds) async {
      await ref.read(accountActionsProvider).addFromLogin(creds);
      if (mounted) Navigator.of(context).pop();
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
      if (mounted) Navigator.of(context).pop();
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
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(DeckSpace.section),
      child: DeckSurface(
        width: 380,
        radius: DeckRadius.lg,
        padding: const EdgeInsets.fromLTRB(
            DeckSpace.xl, DeckSpace.xl, DeckSpace.xl, DeckSpace.lg),
        shadow: [
          BoxShadow(
              color: DeckPalette.tileShadow,
              blurRadius: 28,
              offset: Offset(0, 12)),
        ],
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.s.addAccount,
                style: DeckText.title(color: DeckPalette.text)),
            const SizedBox(height: DeckSpace.xs),
            Text(context.s.addAccountDetail,
                style: DeckText.caption(color: DeckPalette.faint)),
            const SizedBox(height: DeckSpace.xl),
            LoginPanel(login: _login, dense: true),
            const SizedBox(height: DeckSpace.lg),
            Align(
              alignment: Alignment.centerRight,
              child: DeckButton(
                label: context.s.cancel,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
