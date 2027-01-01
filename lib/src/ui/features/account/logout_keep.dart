// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 「退出并保留本机数据」的统一确认与执行。
///
/// 账号管理页（手机）和侧栏账号菜单（桌面）共用这一份：先数待发队列并在确认框
/// 里说明不会丢，确认后只清密码（[AccountActions.detachAccount]）。删除账号是
/// 另一条红色链路，不在这个弹窗里。
Future<void> detachAccountWithConfirm(
  BuildContext context,
  WidgetRef ref,
  DeckAccount account,
) async {
  var pending = 0;
  try {
    final store = ref.read(localStoreFactoryProvider).forAccount(account.id);
    pending = (await store.readQueue()).length;
  } catch (_) {
    // 库暂时打不开也不阻断退出：队列在磁盘上，重登后仍会读取。
  }
  if (!context.mounted) return;

  final s = context.s;
  final ok = await showDeckDialog<bool>(
    context: context,
    builder: (dialogContext) => DeckDialog(
      title: s.logoutKeepTitle,
      icon: Icons.logout,
      iconTone: DeckDialogTone.accent,
      onClose: () => Navigator.of(dialogContext).pop(false),
      actions: [
        DeckButton(
          label: s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(dialogContext).pop(false),
        ),
        DeckButton(
          label: s.logoutKeepConfirm,
          kind: DeckButtonKind.primary,
          dense: true,
          onTap: () => Navigator.of(dialogContext).pop(true),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.logoutKeepDetail,
              style: DeckText.body(color: DeckPalette.sub)),
          if (pending > 0) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: DeckPalette.warn.withValues(alpha: 0.12),
                borderRadius: DeckRadius.mdAll,
                border: Border.all(
                  color: DeckPalette.warn.withValues(alpha: 0.24),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded,
                      size: 16, color: DeckPalette.warn),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      s.logoutKeepPending(pending),
                      style: TextStyle(
                        fontSize: DeckType.caption,
                        height: 1.55,
                        color: DeckPalette.warn,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
  if (ok != true) return;

  await ref.read(accountActionsProvider).detachAccount(account.id);
  if (!context.mounted) return;
  context.toastSuccess(context.s.logoutKeptToast);
}
