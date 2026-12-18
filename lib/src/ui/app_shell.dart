// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/providers.dart';
import 'board_view.dart';
import 'login_view.dart';
import 'settings_view.dart';
import 'sidebar.dart';
import 'theme.dart';
import 'widgets.dart';

/// 应用外壳：左边看板列表，右边当前看板；一个账号都没有时整块让给登录页。
class DeckShell extends ConsumerWidget {
  const DeckShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);
    final view = ref.watch(panelViewProvider);
    final error = ref.watch(panelErrorProvider);

    return Material(
      color: DeckPalette.bg,
      child: settingsAsync.when(
        loading: () => const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        error: (e, _) => EmptyHint(
          icon: Icons.error_outline,
          title: '读取本地账号失败',
          detail: '$e',
        ),
        data: (settings) {
          // 一个账号都没有 → 整页登录引导；已经登录时设置页单独占据整块区域。
          if (!settings.hasAccounts) {
            return const LoginView();
          }
          if (view == PanelView.settings) {
            return Column(
              children: [
                if (error != null)
                  ErrorBanner(
                    message: error,
                    onClose: () =>
                        ref.read(panelErrorProvider.notifier).state = null,
                  ),
                const Expanded(child: SettingsView()),
              ],
            );
          }
          return Column(
            children: [
              if (error != null)
                ErrorBanner(
                  message: error,
                  onClose: () => ref.read(panelErrorProvider.notifier).state = null,
                ),
              const Expanded(
                child: Row(
                  children: [
                    Sidebar(),
                    VerticalDivider(width: 1),
                    Expanded(child: BoardView()),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
