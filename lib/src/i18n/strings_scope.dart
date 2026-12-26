// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';

/// 当前界面语言：设置里的偏好优先，没设过或设成「跟随系统」时看系统语言。
///
/// 系统语言不是中文就用英语（[DeckStrings.resolve]）。设置加载完成前先按系统
/// 语言渲染一帧，不会闪成英语再跳中文——绝大多数中文用户的系统就是中文。
final localeProvider = Provider<Locale>((ref) {
  final preference =
      ref.watch(settingsProvider).valueOrNull?.language ?? DeckLanguage.system;
  return switch (preference) {
    DeckLanguage.en => const Locale('en'),
    DeckLanguage.zh => const Locale('zh'),
    DeckLanguage.system => DeckStrings.resolve(
        WidgetsBinding.instance.platformDispatcher.locale,
      ),
  };
});

/// 跟随 [localeProvider] 的文案。切换语言时也把全局句柄一起更新，
/// 让 core 层（更新器、API 错误）说同一种语言。
final stringsProvider = Provider<DeckStrings>((ref) {
  final strings = DeckStrings.forLocale(ref.watch(localeProvider));
  DeckStrings.current = strings;
  return strings;
});

/// 把文案塞进 widget 树，任何 widget 都能 `context.s` 取到，不必都变成 Consumer。
class DeckStringsScope extends InheritedWidget {
  const DeckStringsScope({
    super.key,
    required this.strings,
    required super.child,
  });

  final DeckStrings strings;

  static DeckStrings of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<DeckStringsScope>();
    // 单独 pump 某个 widget 的测试里没有 scope，退回全局句柄（默认中文）。
    return scope?.strings ?? DeckStrings.current;
  }

  @override
  bool updateShouldNotify(DeckStringsScope oldWidget) =>
      strings != oldWidget.strings;
}

extension DeckStringsContext on BuildContext {
  /// 当前文案：`context.s.save`。
  DeckStrings get s => DeckStringsScope.of(this);
}
