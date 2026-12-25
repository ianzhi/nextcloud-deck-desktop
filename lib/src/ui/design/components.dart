// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'tokens.dart';

export 'tokens.dart';

/// 基础组件层：卡片表面、输入框、按钮、分区、列表行。
///
/// 视图里不再直接写 `BoxDecoration(surface + border + radius)` 和
/// `InputDecoration(...)`——这类组合以前在 5 个文件里重复了 20 多次，
/// 想统一改一处边际就得全改。现在都收敛到这里。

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
        (highlight ? DeckPalette.accent.withValues(alpha: 0.45) : DeckPalette.border);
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

/// 统一的输入框。hint、内边距、圆角、聚焦描边都在这里定。
class DeckField extends StatelessWidget {
  const DeckField({
    super.key,
    required this.controller,
    this.hint,
    this.obscure = false,
    this.enabled = true,
    this.autofocus = false,
    this.textAlign = TextAlign.start,
    this.maxLines = 1,
    this.minLines,
    this.style,
    this.onSubmitted,
    this.onChanged,
    this.prefixIcon,
    this.suffix,
    this.dense = false,
    this.focusNode,
    this.onTapOutside,
  });

  final TextEditingController controller;
  final String? hint;
  final bool obscure;
  final bool enabled;
  final bool autofocus;
  final TextAlign textAlign;
  final int maxLines;
  final int? minLines;
  final TextStyle? style;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final IconData? prefixIcon;
  final Widget? suffix;

  /// 紧凑版：列表里内联编辑用。
  final bool dense;

  /// 内联输入框（比如「添加卡片」）需要自己掌握焦点：失焦就该收起。
  final FocusNode? focusNode;

  /// 点到自己以外的地方。内联输入框用它判断「用户走开了」。
  final void Function(PointerDownEvent event)? onTapOutside;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      enabled: enabled,
      autofocus: autofocus,
      textAlign: textAlign,
      maxLines: obscure ? 1 : maxLines,
      minLines: obscure ? null : minLines,
      style: style ?? DeckText.label(color: DeckPalette.text),
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      focusNode: focusNode,
      onTapOutside: onTapOutside,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: DeckText.body(color: DeckPalette.faint),
        filled: true,
        // 输入框用「凹陷」色而不是卡片色：暗色下卡片和背景本来就很接近，
        // 同色填充会让边界消失。再配一条 hairline 描边，落在页面背景上也看得清。
        fillColor: DeckPalette.bg,
        prefixIcon: prefixIcon == null
            ? null
            : Icon(prefixIcon, size: 15, color: DeckPalette.faint),
        suffixIcon: suffix,
        isDense: dense,
        contentPadding: dense
            ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: DeckRadius.mdAll,
          borderSide: BorderSide(color: DeckPalette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: DeckRadius.mdAll,
          borderSide: BorderSide(color: DeckPalette.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: DeckRadius.mdAll,
          borderSide: BorderSide(color: DeckPalette.accent.withValues(alpha: 0.6)),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: DeckRadius.mdAll,
          borderSide: BorderSide(color: DeckPalette.border),
        ),
      ),
    );
  }
}

enum DeckButtonKind { primary, secondary, ghost }

/// 三种按钮：实心主操作、描边次要操作、纯文字弱操作。
class DeckButton extends StatelessWidget {
  const DeckButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.kind = DeckButtonKind.primary,
    this.busy = false,
    this.dense = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final DeckButtonKind kind;
  final bool busy;
  final bool dense;

  /// 撑满父宽度（表单里的主按钮）。
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    final fontSize = dense ? DeckType.caption : DeckType.label;
    final padding = dense
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 0)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 12);
    final minSize = Size(expand ? double.infinity : 0, dense ? 30 : 40);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(DeckType.buttonRadius),
    );
    final textStyle =
        TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600);

    final child = busy
        ? SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: kind == DeckButtonKind.primary
                  ? Colors.white
                  : DeckPalette.sub,
            ),
          )
        : Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment:
                expand ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              if (icon != null) ...[
                Icon(icon, size: dense ? 13 : 15),
                const SizedBox(width: 5),
              ],
              Text(label),
            ],
          );

    return switch (kind) {
      DeckButtonKind.primary => FilledButton(
          onPressed: enabled ? onTap : null,
          style: FilledButton.styleFrom(
            backgroundColor: DeckPalette.accent,
            foregroundColor: Colors.white,
            disabledBackgroundColor: DeckPalette.surfaceHi,
            disabledForegroundColor: DeckPalette.faint,
            padding: padding,
            minimumSize: minSize,
            shape: shape,
            textStyle: textStyle,
          ),
          child: child,
        ),
      DeckButtonKind.secondary => OutlinedButton(
          onPressed: enabled ? onTap : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: DeckPalette.text,
            side: BorderSide(color: DeckPalette.border),
            padding: padding,
            minimumSize: minSize,
            shape: shape,
            textStyle: textStyle,
          ),
          child: child,
        ),
      DeckButtonKind.ghost => TextButton(
          onPressed: enabled ? onTap : null,
          style: TextButton.styleFrom(
            foregroundColor: DeckPalette.accent,
            minimumSize: minSize,
            padding: dense
                ? const EdgeInsets.symmetric(horizontal: 4)
                : const EdgeInsets.symmetric(horizontal: 8),
            shape: shape,
            textStyle: textStyle,
          ),
          child: child,
        ),
    };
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

/// 小标签：计数、状态、颜色名。
class DeckTag extends StatelessWidget {
  const DeckTag({
    super.key,
    required this.label,
    this.color,
    this.filled = false,
  });

  final String label;
  final Color? color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? DeckPalette.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: filled ? tint : tint.withValues(alpha: 0.18),
        borderRadius: DeckRadius.xsAll,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: DeckType.micro,
          color: filled ? Colors.white : tint,
        ),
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
        Divider(color: DeckPalette.border, height: 1),
        SizedBox(height: gap / 2),
      ],
    );
  }
}
