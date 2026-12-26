// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/donate_card.dart';

/// 桌面端赞赏弹窗。
///
/// 赞赏是一件「看一眼、存张图、关掉」的事，内容就一张码加一个按钮、不需要
/// 滚动，所以按 `docs/DESIGN.md` 的弹窗/跳页规则用弹窗，而不是右栏二级面板。
/// 手机端屏幕装不下这么大的弹窗，仍然是「我的 → 请我喝咖啡」整页。
Future<void> showDonateDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (_) => const _DonateDialog(),
  );
}

class _DonateDialog extends StatelessWidget {
  const _DonateDialog();

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(DeckSpace.section),
      child: DeckSurface(
        width: 420,
        radius: DeckRadius.lg,
        padding: const EdgeInsets.all(DeckSpace.xxl),
        shadow: [
          BoxShadow(
              color: DeckPalette.tileShadow,
              blurRadius: 28,
              offset: const Offset(0, 12)),
        ],
        // 卡片自己不再套一层描边，否则弹窗里会出现大小两层框。
        child: const DonateCard(bare: true),
      ),
    );
  }
}
