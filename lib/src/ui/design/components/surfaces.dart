// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../components.dart';

/// 一块表面：卡片、面板、设置项容器。
class DeckSurface extends StatelessWidget {
  const DeckSurface({
    super.key,
    required this.child,
    this.padding = DeckSpace.card,
    this.radius = DeckRadius.md,
    this.color,
    this.borderColor,
    this.highlight = false,
    this.shadow,
    this.onTap,
    this.width,
    this.margin,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// 默认用 surface；高亮态（当前选中）由 [highlight] 控制叠加 accent 底色。
  final Color? color;
  final Color? borderColor;

  /// 当前项：淡 accent 底 + 强调描边。
  final bool highlight;

  final List<BoxShadow>? shadow;
  final VoidCallback? onTap;
  final double? width;
  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) {
    final fill = color ??
        (highlight
            ? DeckPalette.accent.withValues(alpha: 0.10)
            : DeckPalette.surface);
    final stroke = borderColor ??
        (highlight
            ? DeckPalette.accent.withValues(alpha: 0.45)
            : DeckPalette.border);
    final content = Container(
      width: width,
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: stroke),
        boxShadow: shadow,
      ),
      child: child,
    );
    if (onTap == null) return content;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: content,
      ),
    );
  }
}


/// 带标题和说明的分区，设置页、详情页的每一段都用它。
class DeckSection extends StatelessWidget {
  const DeckSection({
    super.key,
    required this.title,
    this.description,
    this.trailing,
    this.children = const [],
    this.gap = DeckSpace.lg,
  });

  final String title;
  final String? description;
  final Widget? trailing;
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(title,
                style: DeckText.label(
                    color: DeckPalette.text, weight: FontWeight.w600)),
            const Spacer(),
            if (trailing != null) trailing!,
          ],
        ),
        if (description != null) ...[
          const SizedBox(height: DeckSpace.xs),
          Text(description!, style: DeckText.caption(color: DeckPalette.sub)),
        ],
        if (children.isNotEmpty) const SizedBox(height: DeckSpace.lg),
        ...children,
        SizedBox(height: gap),
      ],
    );
  }
}

/// 列表行：头像/图标 + 主标题 + 副标题 + 尾部操作。
class DeckListTile extends StatelessWidget {
  const DeckListTile({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.highlight = false,
    this.onTap,
    this.padding = const EdgeInsets.fromLTRB(12, 10, 8, 10),
  });

  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool highlight;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      highlight: highlight,
      padding: padding,
      onTap: onTap,
      child: Row(
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: DeckSpace.lg)
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DeckText.label(
                            color: DeckPalette.text, weight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: DeckSpace.xxs),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DeckText.micro(color: DeckPalette.sub),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}


/// 分隔线：分区间用。
class DeckDivider extends StatelessWidget {
  const DeckDivider({super.key, this.gap = DeckSpace.section});

  final double gap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(height: gap / 2),
        const DeckHairline(),
        SizedBox(height: gap / 2),
      ],
    );
  }
}


/// 设置页的一组：组名 + 一句灰色说明（同行右边），下面一张卡片装若干行。
///
/// 这是设计稿 04 帧的结构：分组说明只占一行，不再单开一段描述——
/// 原来「组名 → 两行说明 → 控件」的写法，一屏只能放三组。
class DeckGroup extends StatelessWidget {
  const DeckGroup({
    super.key,
    required this.label,
    this.hint,
    this.trailing,
    this.children = const [],
    this.top = 20,
  });

  final String label;

  /// 组名右边的一句说明，用来说明这一组管什么，不是每个选项的解释。
  final String? hint;
  final Widget? trailing;
  final List<Widget> children;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(top: top, bottom: DeckSpace.sm),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: DeckType.title,
                  fontWeight: FontWeight.w700,
                  color: DeckPalette.text,
                ),
              ),
              if (hint != null) ...[
                const SizedBox(width: DeckSpace.sm),
                Expanded(
                  child: Text(
                    hint!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.caption,
                      color: DeckPalette.faint,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              if (trailing != null) trailing!,
            ],
          ),
        ),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: DeckPalette.surface,
            borderRadius: DeckRadius.lgAll,
            border: Border.all(color: DeckPalette.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const DeckHairline(),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}


/// 设置页的一行：图标 → 标题（可带一行小字）→ 右侧摘要 → 箭头。
///
/// 整行可点（右侧摘要跟着一起点），比只让小箭头可点宽得多。
class DeckRow extends StatelessWidget {
  const DeckRow({
    super.key,
    this.icon,
    required this.title,
    this.hint,
    this.trailing,
    this.chevron = false,
    this.onTap,
    this.minHeight = 48,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  });

  final IconData? icon;
  final String title;
  final String? hint;
  final Widget? trailing;
  final bool chevron;
  final VoidCallback? onTap;
  final double minHeight;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: padding,
      child: Row(
        children: [
          if (icon != null) ...[
            SizedBox(
              width: 18,
              child: Center(
                child: Icon(icon, size: 16, color: DeckPalette.sub),
              ),
            ),
            const SizedBox(width: DeckSpace.md),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: DeckType.label,
                    fontWeight: FontWeight.w500,
                    color: DeckPalette.text,
                  ),
                ),
                if (hint != null)
                  Text(
                    hint!,
                    style: TextStyle(
                      fontSize: DeckType.caption,
                      color: DeckPalette.faint,
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: DeckSpace.sm),
            trailing!,
          ],
          if (chevron) ...[
            const SizedBox(width: DeckSpace.xs),
            Icon(Icons.chevron_right, size: 16, color: DeckPalette.faint),
          ],
        ],
      ),
    );
    if (onTap == null) return content;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: content,
      ),
    );
  }
}


/// 一条分割线（横线 / 竖线）。
///
/// 全站只允许用这一个东西画分隔线：线宽是 [DeckStroke.hairline]，颜色是
/// [DeckPalette.divider]。以前 `Container(height: 1, color: ...)` 里
/// 颜色一会儿 border、一会儿 border 加 0.55 透明度，同一屏能出现三种深浅。
class DeckHairline extends StatelessWidget {
  const DeckHairline({
    super.key,
    this.indent = 0,
    this.vertical = false,
    this.extent,
    this.color,
  });

  /// 横线的左缩进 / 竖线的上下缩进。
  final double indent;

  /// true 画竖线（工具栏里分组用）。
  final bool vertical;

  /// 竖线高度，默认 [DeckStroke.vlineHeight]。
  final double? extent;

  /// 线的颜色，默认 [DeckPalette.divider]。页头的底边用 `border`，
  /// 那条线要把「页头」和「内容」切成两块，比行间分割线实一档。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (vertical) {
      return Container(
        width: DeckStroke.hairline,
        height: extent ?? DeckStroke.vlineHeight,
        margin: EdgeInsets.symmetric(horizontal: indent),
        color: color ?? DeckPalette.divider,
      );
    }
    return Container(
      height: DeckStroke.hairline,
      margin: EdgeInsets.only(left: indent),
      color: color ?? DeckPalette.divider,
    );
  }
}

/// 分段控件的三档尺码。
enum DeckSegSize {
  /// 行内：设置页某一行右侧、通知角标样式。
  mini,

  /// 紧凑：工具栏（视图切换）、筛选面板。
  compact,

  /// 常规：表单里独占一行的整宽分段。
  regular,
}

/// 选中态两种画法。
enum DeckSegTone {
  /// 浮起：选中格是 surface 底 + 一像素阴影，像 macOS 的分段控件。工具栏用。
  raised,

  /// 强调：选中格是 accent 淡底 + accent 描边。表单里的选择用。
  accent,
}
