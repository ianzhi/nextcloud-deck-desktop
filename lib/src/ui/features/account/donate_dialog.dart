// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/features/account/donate_card.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';

/// 桌面端赞赏弹窗。
///
/// 赞赏是一件「看一眼、存张图、关掉」的事，内容就一张码加一个按钮、不需要
/// 滚动，所以按 `docs/DESIGN.md` 的弹窗/跳页规则用弹窗，而不是右栏二级面板。
/// 手机端屏幕装不下这么大的弹窗，仍然是「我的 → 请我喝咖啡」整页。
///
/// 外壳走统一弹窗（`DeckDialog`）：标题/说明在头部，「保存收款码」是底栏的
/// 主按钮，正文只有收款码和一行脚注——即 `donate_card.dart` 的 `inDialog` 形态。
Future<void> showDonateDialog(BuildContext context) {
  return showDeckDialog<void>(
    context: context,
    builder: (_) => const _DonateDialog(),
  );
}

class _DonateDialog extends StatefulWidget {
  const _DonateDialog();

  @override
  State<_DonateDialog> createState() => _DonateDialogState();
}

class _DonateDialogState extends State<_DonateDialog> {
  bool _saving = false;

  void _setBusy(bool busy) {
    if (mounted) setState(() => _saving = busy);
  }

  @override
  Widget build(BuildContext context) {
    return DeckDialog(
      title: context.s.donateThanks,
      subtitle: context.s.donateHint,
      icon: Icons.coffee_outlined,
      width: DeckDialogWidth.md,
      onClose: () => Navigator.of(context).pop(),
      child: const DonateCard(bare: true, inDialog: true),
      actions: [
        DeckButton(
          label: _saving ? context.s.donatesaving : context.s.donateSave,
          icon: Icons.download_outlined,
          dense: true,
          busy: _saving,
          onTap: _saving ? null : () => saveDonateQr(context, onBusy: _setBusy),
        ),
      ],
    );
  }
}
