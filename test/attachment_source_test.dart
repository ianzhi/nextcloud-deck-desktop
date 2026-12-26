// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/ui/features/card/attachment_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 附件来源选择：手机上底部面板，桌面上居中弹窗，都返回用户选的那条。
void main() {
  /// 铺一页只有一个「add」按钮的界面，点开选择器后把结果写进 [picked]。
  Future<AttachmentSource? Function()> openPicker(
      WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    AttachmentSource? picked;
    var opened = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: !opened
                ? () async {
                    opened = true;
                    picked = await showAttachmentSourcePicker(context);
                  }
                : null,
            child: const Text('add'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    return () => picked;
  }

  testWidgets('手机上是底部面板，两个入口都在', (tester) async {
    final picked = await openPicker(tester, const Size(390, 844));

    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('从本机选择'), findsOneWidget);
    expect(find.text('从网盘选择'), findsOneWidget);

    await tester.tap(find.text('从本机选择'));
    await tester.pumpAndSettle();
    expect(picked(), AttachmentSource.device);
  });

  testWidgets('桌面上是居中弹窗，能选网盘', (tester) async {
    final picked = await openPicker(tester, const Size(1200, 900));

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(Dialog), findsOneWidget);

    await tester.tap(find.text('从网盘选择'));
    await tester.pumpAndSettle();
    expect(picked(), AttachmentSource.cloud);
  });
}
