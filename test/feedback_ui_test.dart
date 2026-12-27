// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/features/feedback/app_toast_host.dart';
import 'package:flutter_nc_deck/src/ui/pages/feedback_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 反馈页：没写字不能提交，写了能提交也能复制。
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ProviderContainer> pumpFeedback(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [
      configStoreProvider.overrideWith((ref) => ConfigStore()),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      // 提示（toast）由 AppToastHost 统一渲染，挂在 Stack 顶上——
      // 单测里也得把它带上，否则复制成功那条提示没有落点。
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: const Stack(
          children: [FeedbackPage(), AppToastHost()],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('空内容时提交与复制都不可用，写了就能用', (tester) async {
    await pumpFeedback(tester);

    expect(find.text('反馈与建议'), findsOneWidget);

    DeckButton buttonWithLabel(String label) => tester.widget<DeckButton>(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(DeckButton),
          ),
        );

    expect(buttonWithLabel('在 GitHub 提交').onTap, isNull);
    expect(buttonWithLabel('复制内容').onTap, isNull);

    await tester.enterText(find.byType(TextField), '拖动卡片会弹回原位');
    await tester.pumpAndSettle();

    expect(buttonWithLabel('在 GitHub 提交').onTap, isNotNull);
    expect(buttonWithLabel('复制内容').onTap, isNotNull);
  });

  testWidgets('只有 GitHub 一条通道，服务器看板选项已去掉', (tester) async {
    await pumpFeedback(tester);

    // 不再有「这台服务器 / GitHub」二选一，也没有写进自己服务器的入口。
    expect(find.text('这台服务器'), findsNothing);
    expect(find.text('提交到我的 Deck'), findsNothing);
    expect(find.textContaining('只有这台服务器上的人看得到'), findsNothing);

    // 单通道：预填 GitHub issue + 复制 + 已有反馈。
    expect(find.text('在 GitHub 提交'), findsOneWidget);
    expect(find.text('看看已有反馈'), findsOneWidget);
    expect(find.textContaining('GitHub 账号'), findsOneWidget);
  });

  testWidgets('点复制把正文和运行环境一起放进剪贴板', (tester) async {
    await pumpFeedback(tester);

    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.enterText(find.byType(TextField), '希望加一个到期视图');
    await tester.pumpAndSettle();
    await tester.tap(find.text('复制内容'));
    await tester.pumpAndSettle();

    expect(copied, isNotNull);
    expect(copied, startsWith('希望加一个到期视图'));
    expect(copied, contains('### 运行环境'));
    expect(find.text('已复制，可以粘到任何地方'), findsOneWidget);
  });
}
