// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/design/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面端约定：能点的东西一律手型指针。
///
/// Flutter 在 macOS/Windows 上的默认值是箭头（`adaptiveClickable` 只在 web
/// 返回手型），所以主题和自定义可点区域都得显式给 `DeckCursor.click`，
/// 这条测试守住「别哪天又退回箭头」。
void main() {
  testWidgets('主题把按钮、列表行、勾选、开关、单选都设成手型', (tester) async {
    final theme = buildDeckTheme(dark: false);

    expect(
      theme.filledButtonTheme.style?.mouseCursor?.resolve({}),
      DeckCursor.click,
    );
    expect(
      theme.outlinedButtonTheme.style?.mouseCursor?.resolve({}),
      DeckCursor.click,
    );
    expect(
      theme.textButtonTheme.style?.mouseCursor?.resolve({}),
      DeckCursor.click,
    );
    expect(
      theme.iconButtonTheme.style?.mouseCursor?.resolve({}),
      DeckCursor.click,
    );
    expect(theme.listTileTheme.mouseCursor?.resolve({}), DeckCursor.click);
    expect(theme.checkboxTheme.mouseCursor?.resolve({}), DeckCursor.click);
    expect(theme.radioTheme.mouseCursor?.resolve({}), DeckCursor.click);
    expect(theme.switchTheme.mouseCursor?.resolve({}), DeckCursor.click);
  });

  testWidgets('鼠标悬停在可点区域上，系统光标真的变成手型', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildDeckTheme(dark: false),
      home: Scaffold(
        body: Column(children: [
          FilledButton(onPressed: () {}, child: const Text('确定')),
          TextButton(onPressed: () {}, child: const Text('取消')),
          ListTile(title: const Text('一行'), onTap: () {}),
          Checkbox(value: true, onChanged: (_) {}),
          Switch(value: true, onChanged: (_) {}),
        ]),
      ),
    ));
    await tester.pumpAndSettle();

    // 用一个鼠标指针依次挪到各个目标上，读系统实际生效的光标——
    // 比查 widget 属性更接近真机行为（复用一个 id，鼠标只能有一个）。
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    Future<MouseCursor?> cursorOver(Finder target) async {
      await mouse.moveTo(tester.getCenter(target));
      await tester.pumpAndSettle();
      return tester.binding.mouseTracker.debugDeviceActiveCursor(1);
    }

    expect(await cursorOver(find.text('确定')), DeckCursor.click);
    expect(await cursorOver(find.text('取消')), DeckCursor.click);
    expect(await cursorOver(find.text('一行')), DeckCursor.click);
    expect(await cursorOver(find.byType(Checkbox)), DeckCursor.click);
    expect(await cursorOver(find.byType(Switch)), DeckCursor.click);
  });
}
