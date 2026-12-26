// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// 设计令牌：字号、间距、圆角、阴影、动效时长。
///
/// 之前这些数值散在 5 个视图文件里（138 处 fontSize、10 种圆角），
/// 想统一调风格得满仓库搜替换。现在只有这一份定义，改这里就等于改全站。
///
/// 颜色不在这里——颜色早就在 [DeckPalette] 里集中了，那边有亮/暗两套语义色。
class DeckType {
  const DeckType._();

  /// 极小：标签点、计数、脚注。
  static const double micro = 10;

  /// 辅助：说明、次要信息。
  static const double caption = 11.5;

  /// 正文：卡片标题以外的常规文本。
  static const double body = 12.5;

  /// 强调正文：卡片标题、列表主标题。
  static const double label = 13;

  /// 小标题：分区标题。
  static const double title = 15;

  /// 页标题：设置页、引导页的主标题。
  static const double headline = 20;

  /// 标题使用的行高倍数。
  static const double tallLine = 1.55;

  /// 正文使用的行高倍数。
  static const double line = 1.5;

  /// 主操作按钮的圆角，跟卡片保持一致。
  static const double buttonRadius = 8;
}

/// 间距：4 的倍数，避免出现 5、7、9 这种随手数字。
class DeckSpace {
  const DeckSpace._();

  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 6;
  static const double md = 8;
  static const double lg = 10;
  static const double xl = 12;
  static const double xxl = 16;
  static const double section = 26;

  /// 卡片内边距。
  static const EdgeInsets card = EdgeInsets.all(12);

  /// 页面左右留白。
  static const EdgeInsets page =
      EdgeInsets.symmetric(horizontal: 36, vertical: 26);
}

/// 圆角：只有四档，够用且看得出层级。
class DeckRadius {
  const DeckRadius._();

  /// 小标签、色点容器。
  static const double xs = 4;

  /// 头像、徽标。
  static const double sm = 6;

  /// 按钮、输入框、卡片列表项。
  static const double md = 8;

  /// 卡片、面板、对话框。
  static const double lg = 10;

  /// 大块容器（登录页图标底座）。
  static const double xl = 20;

  static BorderRadius get xsAll => BorderRadius.circular(xs);
  static BorderRadius get smAll => BorderRadius.circular(sm);
  static BorderRadius get mdAll => BorderRadius.circular(md);
  static BorderRadius get lgAll => BorderRadius.circular(lg);
  static BorderRadius get xlAll => BorderRadius.circular(xl);
}

/// 阴影：只在浮起的东西上用（拖拽中的卡片、对话框）。
class DeckShadow {
  const DeckShadow._();

  static List<BoxShadow> get card => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.18),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];

  static List<BoxShadow> get floating => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.28),
          blurRadius: 24,
          offset: const Offset(0, 10),
        ),
      ];
}

/// 常用时长，避免各处写不同的毫秒数。
class DeckDuration {
  const DeckDuration._();

  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 180);
}

/// 一组常用的文字样式。视图里直接 `DeckText.caption(color: ...)`，
/// 不再每次手写 TextStyle 的 fontSize/height。
class DeckText {
  const DeckText._();

  static TextStyle micro({Color? color, FontWeight? weight}) => TextStyle(
        fontSize: DeckType.micro,
        color: color,
        fontWeight: weight,
        height: DeckType.line,
      );

  static TextStyle caption({Color? color, FontWeight? weight}) => TextStyle(
        fontSize: DeckType.caption,
        color: color,
        fontWeight: weight,
        height: DeckType.tallLine,
      );

  static TextStyle body({Color? color, FontWeight? weight}) => TextStyle(
        fontSize: DeckType.body,
        color: color,
        fontWeight: weight,
        height: DeckType.line,
      );

  static TextStyle label({Color? color, FontWeight? weight, double? height}) =>
      TextStyle(
        fontSize: DeckType.label,
        color: color,
        fontWeight: weight,
        height: height,
      );

  static TextStyle title({Color? color, FontWeight? weight}) => TextStyle(
        fontSize: DeckType.title,
        color: color,
        fontWeight: weight ?? FontWeight.w700,
      );

  static TextStyle headline({Color? color, FontWeight? weight}) => TextStyle(
        fontSize: DeckType.headline,
        color: color,
        fontWeight: weight ?? FontWeight.w700,
      );
}

/// 鼠标指针令牌。
///
/// Flutter 在 macOS/Windows 上的默认值是「箭头」
/// （`WidgetStateMouseCursor.adaptiveClickable` 只在 web 上返回手型），
/// 桌面上点得动的东西配着箭头，用户会以为点不了。项目里统一按下面的约定来：
/// 能点的地方手型，能按住拖的地方抓手。
class DeckCursor {
  const DeckCursor._();

  /// 可点：按钮、列表行、卡片、标签……一切按下去会有反应的东西。
  static const MouseCursor click = SystemMouseCursors.click;

  /// 可拖：看板卡片、列头这些按住能拖着走的东西。
  static const MouseCursor grab = SystemMouseCursors.grab;
}
