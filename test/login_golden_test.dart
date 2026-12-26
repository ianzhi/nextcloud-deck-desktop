// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/pages/login_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('登录页渲染', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 640));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildDeckTheme(dark: true),
          home: const Scaffold(body: LoginView()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(LoginView),
      matchesGoldenFile('goldens/login_view.png'),
    );
  });
}
