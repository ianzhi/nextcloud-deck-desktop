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

  /// 列表页骨架：单层 16 内边距，上方留一点让第一组标题不贴边，
  /// 底部多留传给滚动条。（我的一天 / 通知 / 回收站 / 账号 / 设置子页）
  static const EdgeInsets listPage = EdgeInsets.fromLTRB(16, 12, 16, 24);

  /// 详情型面板骨架：底部比列表多留一点，最后一组控件不贴着边。
  static const EdgeInsets panelPage = EdgeInsets.fromLTRB(16, 12, 16, 26);

  /// 页面内的区块头（标题 + 计数 + 右侧操作都在这一层）。
  ///
  /// 左 16 与列表内容对齐，上 16 与上一块拉开，下 4 让标题贴近自己的内容。
  static const EdgeInsets sectionHeader = EdgeInsets.fromLTRB(16, 16, 16, 4);

  /// 面板里的一行：行首 12、行尾 8（给尾部的图标留位置）。
  static const EdgeInsets row = EdgeInsets.fromLTRB(12, 10, 8, 10);
}

/// 控件尺寸：桌面外壳的固定骨架尺寸。
///
/// 这些数字以前散在 sidebar / board_view 里各写一遍（搜索框 32、导航行 34、
/// 图标按钮 28……），改一次要满仓库搜。现在统一在这里，设计稿里的每一块
/// 都能对上一个令牌。
class DeckSize {
  const DeckSize._();

  /// 系统标题栏高度。原生绘制，这里只是让设计稿和文档有同一个数。
  static const double titleBar = 32;

  /// 侧栏展开宽度。
  static const double sidebar = 236;

  /// 侧栏收起后的图标条宽度。
  static const double sidebarRail = 56;

  /// 品牌行标识块边长。
  static const double brandMark = 20;

  /// 侧栏搜索框高度。
  static const double search = 32;

  /// 跨看板导航行（我的一天 / 通知 / 看板回收站）高度。
  static const double navRow = 34;

  /// 看板行高度。
  static const double listRow = 32;

  /// 图标按钮的两种尺寸：紧凑（侧栏小开关 24）、常规（28）。
  static const double iconBtnTight = 24;
  static const double iconBtn = 28;

  /// 面板开关（侧栏收起/展开）按钮边长。
  static const double panelToggle = 24;

  /// Markdown 编辑器工具条高度。
  static const double toolbar = 32;

  /// 工具条上单个格式按钮的边长（26 → 32 高的条里上下各留 3）。
  static const double toolButton = 26;

  /// 看板列宽（桌面）。278 是设计稿量出来的：一行卡片标题大约 15 个汉字。
  static const double boardColumn = 278;

  /// 看板头部高度：和系统标题栏一样是一条 56 的横带。
  static const double boardHeader = 56;

  /// 列头色点。
  static const double boardDot = 8;

  /// 分段控件三档高度：行内 / 工具栏与面板 / 表单整宽。
  static const double segMini = 20;
  static const double segCompact = 26;
  static const double segRegular = 32;

  /// 按钮两档高度：紧凑（行尾、工具栏，与列表行 32 齐平）/ 常规（表单主
  /// 按钮、弹窗底部）。高度是按钮的几何高度，内距由 [DeckButton] 按字号算，
  /// 不要在使用处再写死 width / height / padding。
  static const double buttonDense = 32;
  static const double button = 38;

  /// 弹窗里的选项行：40 高，比列表行松一点（弹窗里点击目标要更好按）。
  static const double dialogOption = 40;

  /// 行内文字操作（链接式按钮）两档高度：带内边距的小热区，不做成方块。
  static const double linkDense = 26;
  static const double link = 30;

  /// 图标按钮的内边距：桌面 5（热区 26–28），触屏 8。
  static const double iconBtnPadDesktop = 5;
  static const double iconBtnPadTouch = 8;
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

  /// 按钮圆角。跟卡片同一档，不让按钮比它所在的卡片更圆。
  static const double button = md;

  static BorderRadius get xsAll => BorderRadius.circular(xs);
  static BorderRadius get smAll => BorderRadius.circular(sm);
  static BorderRadius get mdAll => BorderRadius.circular(md);
  static BorderRadius get lgAll => BorderRadius.circular(lg);
  static BorderRadius get xlAll => BorderRadius.circular(xl);
}

/// 线宽：全站只有两种——分割线和描边。
///
/// 以前各处写 `height: 1` / `Divider(height: 1, thickness: 1)`，颜色还各挑
/// `border` 或 `border.withValues(alpha: 0.55)`，于是同一屏里出现三种深浅的
/// 分隔线。现在线宽只在这里定，颜色只走 [DeckPalette.divider]。
class DeckStroke {
  const DeckStroke._();

  /// 分割线：一条 1px 的细线。
  static const double hairline = 1;

  /// 控件描边：卡片、分段轨道、输入框。
  static const double outline = 1;

  /// 竖直分隔（工具栏里分组用）的高度。
  static const double vlineHeight = 20;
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
