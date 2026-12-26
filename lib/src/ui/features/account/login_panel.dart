// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/login_controller.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 登录 / 添加账号的表单本体：只有这一份。
///
/// 三个地方用它，界面必须长得一样：
/// - `LoginView`：首次启动的整页，外面套品牌头 + 欢迎语；
/// - 桌面端「添加账号」弹窗：外面套标题 + 一行说明；
/// - 窄屏「我的 → 账号」页：列表底下展开这一段。
///
/// 外壳（页面还是弹窗、有没有品牌头）由调用方决定，表单自己不管容器：
/// 地址 → 在浏览器中授权（等待时换成进度卡片）→ 出错提示 → 应用密码兜底。
class LoginPanel extends StatelessWidget {
  const LoginPanel({super.key, required this.login, this.dense = false});

  final LoginController login;

  /// 嵌在弹窗、列表里的紧凑版：不显示底部那段浏览器说明，间距收一档。
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DeckField(
          controller: login.url,
          enabled: !login.waiting && !login.busy,
          hint: context.s.loginServerHint,
          onSubmitted: (_) => login.startBrowserLogin(),
        ),
        SizedBox(height: dense ? DeckSpace.md : DeckSpace.xl),
        if (login.waiting)
          _WaitingForBrowser(
            onReopen: login.reopenBrowser,
            onCancel: login.cancel,
          )
        else
          DeckButton(
            label: context.s.loginInBrowser,
            icon: Icons.open_in_browser,
            busy: login.busy,
            expand: true,
            onTap: login.startBrowserLogin,
          ),
        if (login.error != null) ...[
          const SizedBox(height: DeckSpace.xl),
          DeckSurface(
            padding: const EdgeInsets.symmetric(
                horizontal: DeckSpace.xl, vertical: DeckSpace.md),
            color: DeckPalette.danger.withValues(alpha: 0.10),
            borderColor: Colors.transparent,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.error_outline, size: 14, color: DeckPalette.danger),
                const SizedBox(width: DeckSpace.md),
                Expanded(
                  child: Text(
                    login.error!,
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
        SizedBox(height: dense ? DeckSpace.xl : 18),
        _ManualFallback(login: login),
        if (!dense) ...[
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
        border: Border.all(color: DeckPalette.accent.withValues(alpha: 0.35)),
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
                  style:
                      TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: DeckSpace.sm),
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
              style:
                  TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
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
        const SizedBox(height: DeckSpace.sm),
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
          label: context.s.loginConnectWithPassword,
          busy: login.busy,
          expand: true,
          onTap: login.saveManual,
        ),
        const SizedBox(height: DeckSpace.md),
        Text(
          context.s.loginFillServerHint,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: DeckType.micro, color: DeckPalette.faint),
        ),
      ],
    );
  }
}
