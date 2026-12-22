// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/state/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/feedback_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
      child: MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: const FeedbackPage(),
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

    expect(buttonWithLabel('提交到我的 Deck').onTap, isNull);
    expect(buttonWithLabel('复制内容').onTap, isNull);

    await tester.enterText(find.byType(TextField), '拖动卡片会弹回原位');
    await tester.pumpAndSettle();

    expect(buttonWithLabel('提交到我的 Deck').onTap, isNotNull);
    expect(buttonWithLabel('复制内容').onTap, isNotNull);
  });

  testWidgets('默认走自己的服务器，切到 GitHub 才出现公开 issue 相关文案', (tester) async {
    await pumpFeedback(tester);

    // 默认：写进服务器看板，不展示"已有反馈"这类 GitHub 专属入口。
    expect(find.text('这台服务器'), findsOneWidget);
    expect(find.textContaining('只有这台服务器上的人看得到'), findsOneWidget);
    expect(find.text('看看已有反馈'), findsNothing);
    expect(find.text('提交到我的 Deck'), findsOneWidget);

    await tester.tap(find.text('GitHub'));
    await tester.pumpAndSettle();

    expect(find.textContaining('GitHub 账号'), findsOneWidget);
    expect(find.text('在 GitHub 提交'), findsOneWidget);
    expect(find.text('看看已有反馈'), findsOneWidget);

    // 切回服务器，文案跟着回来。
    await tester.tap(find.text('这台服务器'));
    await tester.pumpAndSettle();
    expect(find.text('在 GitHub 提交'), findsNothing);
    expect(find.text('提交到我的 Deck'), findsOneWidget);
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
