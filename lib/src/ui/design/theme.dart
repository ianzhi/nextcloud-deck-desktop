// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/ui/design/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// 全局配色。亮/暗两套值，`DeckPalette.use(dark)` 切一次，
/// 之后所有 `DeckPalette.xxx` 都读到当前那一套。
///
/// 用可变的静态字段而不是 const：这套颜色被上百处 widget 直接引用，
/// 改成「按 context 取」会把每个文件都翻一遍，收益不抵风险。
/// 代价是切换主题时必须整棵子树重建，所以根节点上挂了 brightness 的 key。
class DeckPalette {
  static bool _dark = true;
  static DeckAccent _accent = DeckAccent.blue;

  /// 配色是全局可变状态：整棵树在切亮暗、换强调色时按 key 重建一次
  /// （见 [DeckApp]），所以这里不做 ChangeNotifier。
  static void use({required bool dark, DeckAccent accent = DeckAccent.blue}) {
    _dark = dark;
    _accent = accent;
  }

  static bool get isDark => _dark;
  static DeckAccent get accentKind => _accent;

  static Color get bg =>
      _dark ? const Color(0xFF17171B) : const Color(0xFFF6F6F8);
  static Color get surface =>
      _dark ? const Color(0xFF202027) : const Color(0xFFFFFFFF);
  static Color get surfaceHi =>
      _dark ? const Color(0xFF2A2A33) : const Color(0xFFECECF1);
  static Color get border =>
      _dark ? const Color(0x1FFFFFFF) : const Color(0x14000000);

  /// 分割线：比 [border] 再淡一档。
  ///
  /// 描边负责「框住一块」（卡片、输入框、分段轨道），分割线只在同色块里
  /// 「切行」；两者用同一个深浅，卡片就会显得里外都是边、界面发灰。
  static Color get divider =>
      _dark ? const Color(0x14FFFFFF) : const Color(0x0D000000);

  /// 看板列的底：一层比页面亮一点点（暗色）/比页面深一点点（浅色）的膜。
  ///
  /// 浅色最初照设计稿不画底不画框，结果白卡和页面一样白，列的范围完全
  /// 看不出来；现在改成「浅色页面 → 略深的列槽 → 纯白卡片」三层。
  static Color get column =>
      _dark ? const Color(0x06FFFFFF) : const Color(0x0A000000);

  /// 看板列的描边：浅色下要一条比这层膜更实一点点的边，不然列头会被
  /// 底下滚动的卡片带着糊成一片。
  static Color get columnLine =>
      _dark ? const Color(0x0DFFFFFF) : const Color(0x0F000000);

  /// 小胶囊底（列头张数、卡片计数这类 10 号字的底）。
  static Color get pill =>
      _dark ? const Color(0x0FFFFFFF) : const Color(0x0A000000);

  /// 卡片的纸面阴影：一层贴边浅影，让白卡从列的底上浮起来。
  static Color get tileShadow =>
      _dark ? const Color(0x40000000) : const Color(0x0F141428);
  static Color get text =>
      _dark ? const Color(0xFFEDEDF2) : const Color(0xFF1B1B1F);
  static Color get sub =>
      _dark ? const Color(0xFF9A9AA6) : const Color(0xFF5D5D6A);
  static Color get faint =>
      _dark ? const Color(0xFF6A6A75) : const Color(0xFF8B8B96);
  static Color get accent => accentColor(_accent, dark: _dark);

  /// 强调色在亮暗两套底色上饱和度不一样：暗底要提亮，亮底要压深，
  /// 否则同一个色号在深色面板上会显得发灰、在白色面板上又会刺眼。
  static Color accentColor(DeckAccent kind, {required bool dark}) {
    switch (kind) {
      case DeckAccent.blue:
        return dark ? const Color(0xFF4C8DFF) : const Color(0xFF2F6FEB);
      case DeckAccent.teal:
        return dark ? const Color(0xFF2FD3C6) : const Color(0xFF0E8C82);
      case DeckAccent.green:
        return dark ? const Color(0xFF3DDC84) : const Color(0xFF1E8E3E);
      case DeckAccent.amber:
        return dark ? const Color(0xFFFFA733) : const Color(0xFFB8620A);
      case DeckAccent.purple:
        return dark ? const Color(0xFFB07CFF) : const Color(0xFF6B3FD4);
      case DeckAccent.pink:
        return dark ? const Color(0xFFFF6FA5) : const Color(0xFFC2185B);
    }
  }

  static Color get danger =>
      _dark ? const Color(0xFFFF5F57) : const Color(0xFFD93025);
  static Color get warn =>
      _dark ? const Color(0xFFFFB020) : const Color(0xFFB26B00);
  static Color get ok =>
      _dark ? const Color(0xFF30D158) : const Color(0xFF1E8E3E);
}

/// 界面基准字体：直接点名各平台自带的中文 UI 字体。
///
/// 不点名的话，每段中文都要走一遍「Roboto 没有这个字形 → 逐级找 fallback」
/// 的字体匹配，而这个代价是按 Text 逐段付的：21 张卡就是上百段文字，
/// 实测首屏那一帧的布局时间主要花在这里。指定的字体名在各系统上都存在，
/// 找不到时仍会回退到默认，所以这只是把「确定的结果」提前告诉引擎。
String? get deckUiFontFamily {
  if (Platform.isMacOS || Platform.isIOS) return 'PingFang SC';
  if (Platform.isWindows) return 'Microsoft YaHei';
  if (Platform.isLinux) return 'Noto Sans CJK SC';
  return null;
}

ThemeData buildDeckTheme({
  bool dark = true,
  DeckAccent accent = DeckAccent.blue,
}) {
  DeckPalette.use(dark: dark, accent: accent);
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
      fontFamily: deckUiFontFamily,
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
    // 桌面端一律手型指针。Material 的默认值是「非 web 平台给箭头」，
    // 这里在主题层统一改掉，省得每个按钮/列表行各写一遍。
    filledButtonTheme: const FilledButtonThemeData(
      style: ButtonStyle(mouseCursor: WidgetStatePropertyAll(DeckCursor.click)),
    ),
    outlinedButtonTheme: const OutlinedButtonThemeData(
      style: ButtonStyle(mouseCursor: WidgetStatePropertyAll(DeckCursor.click)),
    ),
    textButtonTheme: const TextButtonThemeData(
      style: ButtonStyle(mouseCursor: WidgetStatePropertyAll(DeckCursor.click)),
    ),
    iconButtonTheme: const IconButtonThemeData(
      style: ButtonStyle(mouseCursor: WidgetStatePropertyAll(DeckCursor.click)),
    ),
    listTileTheme: const ListTileThemeData(
      mouseCursor: WidgetStatePropertyAll(DeckCursor.click),
    ),
    checkboxTheme: const CheckboxThemeData(
      mouseCursor: WidgetStatePropertyAll(DeckCursor.click),
    ),
    radioTheme: const RadioThemeData(
      mouseCursor: WidgetStatePropertyAll(DeckCursor.click),
    ),
    switchTheme: const SwitchThemeData(
      mouseCursor: WidgetStatePropertyAll(DeckCursor.click),
    ),
  );
}
