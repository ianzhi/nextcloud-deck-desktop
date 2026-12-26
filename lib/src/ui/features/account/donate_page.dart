// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/features/account/donate_card.dart';

/// 桌面端的赞赏面板：设置「关于」里点进来，只换右栏，侧栏不动。
///
/// 页头跟许可协议、第三方组件同一套（`DeckPaneHeader`），内容就是那张
/// 和手机端共用的 [DonateCard]，居中一列 420。
class DonatePage extends StatelessWidget {
  const DonatePage({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: DeckSpace.page,
      child: DeckPageWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DeckPaneHeader(
              title: context.s.donateSection,
              subtitle: context.s.donateDetail,
              onBack: onBack,
              padding: EdgeInsets.zero,
            ),
            const SizedBox(height: DeckSpace.section),
            Expanded(
              child: SingleChildScrollView(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: const DonateCard(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
