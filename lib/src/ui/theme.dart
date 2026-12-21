// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'design/tokens.dart';

/// 全局配色。亮/暗两套值，`DeckPalette.use(dark)` 切一次，
/// 之后所有 `DeckPalette.xxx` 都读到当前那一套。
///
/// 用可变的静态字段而不是 const：这套颜色被上百处 widget 直接引用，
/// 改成「按 context 取」会把每个文件都翻一遍，收益不抵风险。
/// 代价是切换主题时必须整棵子树重建，所以根节点上挂了 brightness 的 key。
class DeckPalette {
  static bool _dark = true;

  static void use({required bool dark}) => _dark = dark;

  static bool get isDark => _dark;

  static Color get bg =>
      _dark ? const Color(0xFF17171B) : const Color(0xFFF6F6F8);
  static Color get surface =>
      _dark ? const Color(0xFF202027) : const Color(0xFFFFFFFF);
  static Color get surfaceHi =>
      _dark ? const Color(0xFF2A2A33) : const Color(0xFFECECF1);
  static Color get border =>
      _dark ? const Color(0x1FFFFFFF) : const Color(0x14000000);
  static Color get text =>
      _dark ? const Color(0xFFEDEDF2) : const Color(0xFF1B1B1F);
  static Color get sub =>
      _dark ? const Color(0xFF9A9AA6) : const Color(0xFF5D5D6A);
  static Color get faint =>
      _dark ? const Color(0xFF6A6A75) : const Color(0xFF8B8B96);
  static Color get accent =>
      _dark ? const Color(0xFF4C8DFF) : const Color(0xFF2F6FEB);
  static Color get danger =>
      _dark ? const Color(0xFFFF5F57) : const Color(0xFFD93025);
  static Color get warn =>
      _dark ? const Color(0xFFFFB020) : const Color(0xFFB26B00);
  static Color get ok =>
      _dark ? const Color(0xFF30D158) : const Color(0xFF1E8E3E);
}

ThemeData buildDeckTheme({bool dark = true}) {
  DeckPalette.use(dark: dark);
  final base = dark
      ? ThemeData.dark(useMaterial3: true)
      : ThemeData.light(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: DeckPalette.bg,
    canvasColor: DeckPalette.bg,
    colorScheme: base.colorScheme.copyWith(
      primary: DeckPalette.accent,
      surface: DeckPalette.surface,
      error: DeckPalette.danger,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: DeckPalette.text,
      displayColor: DeckPalette.text,
      fontSizeFactor: 1.0,
    ),
    // 页面过渡跟随平台：iOS/macOS 用系统的横向推入（还能边缘右滑返回），
    // Android 用 Material 3 的共享轴缩放；两者都是各自系统的默认手感。
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
        TargetPlatform.fuchsia: ZoomPageTransitionsBuilder(),
        TargetPlatform.linux: ZoomPageTransitionsBuilder(),
        TargetPlatform.windows: ZoomPageTransitionsBuilder(),
      },
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 400),
      textStyle: TextStyle(fontSize: DeckType.caption, color: DeckPalette.text),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: DeckPalette.border,
      thickness: 1,
      space: 1,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStatePropertyAll(DeckPalette.surfaceHi),
      thickness: const WidgetStatePropertyAll(4),
    ),
  );
}
