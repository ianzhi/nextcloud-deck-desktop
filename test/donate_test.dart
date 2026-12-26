// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/ui/pages/me_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 赞赏页：一张收款码加上说明，不夹带别的东西。
void main() {
  testWidgets('赞赏页显示收款码、保存按钮和自愿说明', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(home: MeDonatePage()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('请我喝咖啡'), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, 'assets/branding/donate.png');
    // 这页不该出现任何"购买/解锁"意味的按钮。
    expect(find.byType(ElevatedButton), findsNothing);
    // 图要能存下来：按钮在，且点之前不是"保存中"。
    expect(find.text('保存收款码'), findsOneWidget);
    expect(find.text('保存中…'), findsNothing);
    expect(find.textContaining('解锁'), findsOneWidget);
  });
}
