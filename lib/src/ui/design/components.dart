// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/design/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

export 'tokens.dart';

/// 基础组件层：卡片表面、输入框、按钮、分区、列表行。
///
/// 视图里不再直接写 `BoxDecoration(surface + border + radius)` 和
/// `InputDecoration(...)`——这类组合以前在 5 个文件里重复了 20 多次，
/// 想统一改一处边际就得全改。现在都收敛到这里。

/// 宽屏限宽容器：可用宽度超过上限时把内容夹到上限并居中。
///
/// 桌面上窗口可能 1400 宽，列表行被拉成一整条会非常难读（眼睛从左边扫到
/// 最右边才找到尾部的日期）。所以列表页和它的页头统一套这层限宽，超出的
/// 宽度变成左右留白；手机上宽度本来就不足上限，原样返回。
///
/// 上限来自设置里的「内容宽度」：定宽 = [defaultMax] 居中，全宽 = 不夹。
/// 这样列表页自己不用关心设置项存在与否，改设置后所有列表页一起重排。
///
/// 注意：这里用父级给的约束（也就是主区实际可用宽度），不要用
/// `MediaQuery.sizeOf`——那个是整窗宽度，含侧栏，会让居中的位置整体偏右。
class DeckPageWidth extends ConsumerWidget {
  const DeckPageWidth({super.key, required this.child, this.maxWidth});

  /// 定宽模式下正文的最大宽度。行再宽，目光横跳距离就受不了了。
  static const double defaultMax = 760;

  final Widget child;

  /// 显式指定上限（不受设置影响）；null 表示按设置走。
  final double? maxWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final limit = maxWidth ??
        (ref.watch(settingsProvider).valueOrNull?.contentWidth ==
                DeckContentWidth.full
            ? null
            : defaultMax);
    if (limit == null) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= limit) return child;
        // 只夹宽度，不碰高度：页头（Row）要按自身高度排版，
        // 列表则从父级拿到有界高度、自己撑满。
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: limit, child: child),
        );
      },
    );
  }
}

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
          borderSide:
              BorderSide(color: DeckPalette.accent.withValues(alpha: 0.6)),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: DeckRadius.mdAll,
          borderSide: BorderSide(color: DeckPalette.border),
        ),
      ),
    );
  }
}

enum DeckButtonKind { primary, secondary, ghost, danger }

/// 全局按钮：实心主操作、浅底描边次要操作、纯文字弱操作、危险操作。
///
/// 规则（见 `docs/DESIGN.md` 2.1）：
/// - 高度只走 [DeckSize.button] / [DeckSize.buttonDense] 两档，内距由字号算，
///   **使用处不要再写死 width / height / padding**。要撑满父宽用 [expand]。
/// - 文字行高钉死 1.15：换字号、换平台字体都不会把按钮算高算矮。
/// - 桌面端点按热区就是按钮本身（shrinkWrap），触屏平台保留系统的 48 热区。
/// - 只有这里能出现实心/描边按钮；句子里的小操作走 [DeckLinkButton]。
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
    this.tint,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final DeckButtonKind kind;
  final bool busy;
  final bool dense;

  /// 只对 `secondary` / `ghost` 生效：换文字（和描边）的颜色，用来表达危险等
  /// 语义。实心两种（primary / danger）底色已经说明了态度，忽略此参数。
  final Color? tint;

  /// 撑满父宽度（表单里的主按钮）。
  final bool expand;

  /// 桌面端不要隐形点击热区，触屏保留（手指需要更大的可点范围）。
  static MaterialTapTargetSize _tapTarget(BuildContext context) {
    final platform = Theme.of(context).platform;
    final touch = platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.fuchsia;
    return touch
        ? MaterialTapTargetSize.padded
        : MaterialTapTargetSize.shrinkWrap;
  }

  static WidgetStateProperty<MouseCursor> _cursor(bool enabled) =>
      WidgetStatePropertyAll(
        enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      );

  /// hover / 按下时叠在底色上的一层：实心按钮提亮，浅底按钮吃 accent。
  WidgetStateProperty<Color?> _overlay() {
    final solid =
        kind == DeckButtonKind.primary || kind == DeckButtonKind.danger;
    return WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return null;
      if (solid) {
        if (states.contains(WidgetState.pressed)) {
          return Colors.white.withValues(alpha: 0.18);
        }
        if (states.contains(WidgetState.hovered)) {
          return Colors.white.withValues(alpha: 0.10);
        }
        return null;
      }
      if (states.contains(WidgetState.pressed)) {
        return DeckPalette.accent.withValues(alpha: 0.14);
      }
      if (states.contains(WidgetState.hovered)) {
        return DeckPalette.accent.withValues(alpha: 0.08);
      }
      return null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    final height = dense ? DeckSize.buttonDense : DeckSize.button;
    // dense 12 号、常规 13 号：跟 caption / label 对齐，dense 比 caption 多半号
    // 是因为 11.5 在高 DPI 屏上偏小。
    final fontSize = dense ? DeckType.caption + 0.5 : DeckType.label;
    final iconSize = dense ? 14.0 : 15.0;
    final hPad = dense ? DeckSpace.lg : DeckSpace.xxl;
    final vPad = dense ? 8.0 : 10.0;
    // ghost 没有底色，水平内距比有形状的按钮收一档。
    final ghostHPad = dense ? DeckSpace.md : DeckSpace.lg;

    final minSize = Size(expand ? double.infinity : 0, height);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(DeckRadius.button),
    );
    final textStyle = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w600,
      height: 1.15,
    );

    final child = busy
        ? SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: kind == DeckButtonKind.primary ||
                      kind == DeckButtonKind.danger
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
                Icon(icon, size: iconSize),
                const SizedBox(width: DeckSpace.sm),
              ],
              Text(label),
            ],
          );

    final button = switch (kind) {
      DeckButtonKind.primary => FilledButton(
          onPressed: enabled ? onTap : null,
          style: FilledButton.styleFrom(
            backgroundColor: DeckPalette.accent,
            foregroundColor: Colors.white,
            disabledBackgroundColor: DeckPalette.surfaceHi,
            disabledForegroundColor: DeckPalette.faint,
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
            minimumSize: minSize,
            shape: shape,
            textStyle: textStyle,
            tapTargetSize: _tapTarget(context),
            visualDensity: VisualDensity.standard,
          ).copyWith(
            overlayColor: _overlay(),
            mouseCursor: _cursor(enabled),
          ),
          child: child,
        ),
      DeckButtonKind.danger => FilledButton(
          onPressed: enabled ? onTap : null,
          style: FilledButton.styleFrom(
            backgroundColor: DeckPalette.danger,
            foregroundColor: Colors.white,
            disabledBackgroundColor: DeckPalette.surfaceHi,
            disabledForegroundColor: DeckPalette.faint,
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
            minimumSize: minSize,
            shape: shape,
            textStyle: textStyle,
            tapTargetSize: _tapTarget(context),
            visualDensity: VisualDensity.standard,
          ).copyWith(
            overlayColor: _overlay(),
            mouseCursor: _cursor(enabled),
          ),
          child: child,
        ),
      DeckButtonKind.secondary => OutlinedButton(
          onPressed: enabled ? onTap : null,
          style: OutlinedButton.styleFrom(
            foregroundColor: tint ?? DeckPalette.text,
            // 次要操作用「浅底 + 描边」：只描边不填底时，压在卡片上看不出可点。
            backgroundColor: DeckPalette.surfaceHi,
            side: BorderSide(
                color: tint == null
                    ? DeckPalette.border
                    : tint!.withValues(alpha: 0.42)),
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: vPad),
            minimumSize: minSize,
            shape: shape,
            textStyle: textStyle,
            tapTargetSize: _tapTarget(context),
            visualDensity: VisualDensity.standard,
          ).copyWith(
            overlayColor: _overlay(),
            mouseCursor: _cursor(enabled),
          ),
          child: child,
        ),
      DeckButtonKind.ghost => TextButton(
          onPressed: enabled ? onTap : null,
          style: TextButton.styleFrom(
            foregroundColor: tint ?? DeckPalette.accent,
            padding:
                EdgeInsets.symmetric(horizontal: ghostHPad, vertical: vPad),
            minimumSize: minSize,
            shape: shape,
            textStyle: textStyle,
            tapTargetSize: _tapTarget(context),
            visualDensity: VisualDensity.standard,
          ).copyWith(
            overlayColor: _overlay(),
            mouseCursor: _cursor(enabled),
          ),
          child: child,
        ),
    };
    return MouseRegion(cursor: DeckCursor.click, child: button);
  }
}

/// 行内文字操作：「选日期」「清空」「加载更多」「+ 添加负责人」这类。
///
/// 和 [DeckButton] 的分工：**有形状的是按钮，长在句子里/行尾的是链接式操作**。
/// 以前这些地方各写一份 `TextButton.styleFrom(...)`，字号、内距、颜色有七八种，
/// 现在统一到这里：字号跟 [dense] 两档走，颜色默认 accent，禁用自动变 faint。
class DeckLinkButton extends StatelessWidget {
  const DeckLinkButton({
    super.key,
    required this.label,
    required this.onTap,
    this.color,
    this.icon,
    this.dense = true,
    this.busy = false,
  });

  final String label;
  final VoidCallback? onTap;

  /// 语义色（如 danger / ok）；不传就用 accent。
  final Color? color;
  final IconData? icon;
  final bool dense;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    final fontSize = dense ? DeckType.caption : DeckType.body;
    final iconSize = dense ? 12.0 : 13.0;
    final tint = enabled ? (color ?? DeckPalette.accent) : DeckPalette.faint;
    final child = busy
        ? SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 1.6, color: tint),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: iconSize),
                const SizedBox(width: DeckSpace.xs),
              ],
              Text(label),
            ],
          );
    final button = TextButton(
      onPressed: enabled ? onTap : null,
      style: TextButton.styleFrom(
        foregroundColor: tint,
        padding: EdgeInsets.symmetric(
          horizontal: dense ? DeckSpace.md : DeckSpace.lg,
          vertical: DeckSpace.xs,
        ),
        minimumSize: Size(0, dense ? DeckSize.linkDense : DeckSize.link),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.standard,
        textStyle: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DeckRadius.sm),
        ),
      ).copyWith(
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) {
            return tint.withValues(alpha: 0.14);
          }
          if (states.contains(WidgetState.hovered)) {
            return tint.withValues(alpha: 0.08);
          }
          return null;
        }),
        mouseCursor: WidgetStatePropertyAll(
          enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        ),
      ),
      child: child,
    );
    return MouseRegion(cursor: DeckCursor.click, child: button);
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

/// 分段控件（切换卡）：一组互斥选项，轨道上只有一格亮。
///
/// 之前全站有五套手写的：视图切换、筛选面板的到期、设置页行内、通知角标、
/// 我的页整宽分段——高度 20/22/24/26/28 五种，选中态有的 accent 淡底、
/// 有的 surface 浮起，相邻两页看着像两个产品。现在只有这一个实现，
/// 尺码与色调由 [DeckSegSize] / [DeckSegTone] 决定。
class DeckSegmented<T> extends StatelessWidget {
  const DeckSegmented({
    super.key,
    required this.values,
    required this.value,
    required this.labelOf,
    required this.onChanged,
    this.iconOf,
    this.size = DeckSegSize.mini,
    this.tone = DeckSegTone.raised,
    this.fill = false,
  });

  final List<T> values;
  final T value;
  final String Function(BuildContext, T) labelOf;
  final ValueChanged<T> onChanged;

  /// 每格前面要不要图标。
  final IconData? Function(T)? iconOf;

  final DeckSegSize size;
  final DeckSegTone tone;

  /// 平分整行宽度（表单里的整宽分段）；false 时按内容收窄。
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final height = switch (size) {
      DeckSegSize.mini => DeckSize.segMini,
      DeckSegSize.compact => DeckSize.segCompact,
      DeckSegSize.regular => DeckSize.segRegular,
    };
    final fontSize =
        size == DeckSegSize.regular ? DeckType.body : DeckType.caption;
    final padH = switch (size) {
      DeckSegSize.mini => 9.0,
      DeckSegSize.compact => 10.0,
      DeckSegSize.regular => 12.0,
    };
    final trackRadius =
        size == DeckSegSize.mini ? DeckRadius.smAll : DeckRadius.mdAll;
    final itemRadius =
        size == DeckSegSize.mini ? DeckRadius.xsAll : DeckRadius.smAll;

    Widget cell(T option) {
      final selected = option == value;
      final fg = selected ? DeckPalette.text : DeckPalette.sub;
      final icon = iconOf?.call(option);
      final box = AnimatedContainer(
        duration: DeckDuration.fast,
        height: height,
        padding: EdgeInsets.symmetric(horizontal: padH),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: !selected
              ? Colors.transparent
              : tone == DeckSegTone.raised
                  ? DeckPalette.surface
                  : DeckPalette.accent.withValues(alpha: 0.14),
          borderRadius: itemRadius,
          border: Border.all(
            color: selected && tone == DeckSegTone.accent
                ? DeckPalette.accent.withValues(alpha: 0.42)
                : Colors.transparent,
          ),
          boxShadow: selected && tone == DeckSegTone.raised
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 2,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: size == DeckSegSize.mini ? 12 : 13,
                color: selected && tone == DeckSegTone.accent
                    ? DeckPalette.accent
                    : fg,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              labelOf(context, option),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: fg,
              ),
            ),
          ],
        ),
      );
      return MouseRegion(
        cursor: DeckCursor.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(option),
          child: box,
        ),
      );
    }

    final cells = <Widget>[
      for (var i = 0; i < values.length; i++) ...[
        if (i > 0) const SizedBox(width: DeckSpace.xxs),
        if (fill) Expanded(child: cell(values[i])) else cell(values[i]),
      ],
    ];

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: trackRadius,
        border: Border.all(color: DeckPalette.border),
      ),
      child: Row(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: cells,
      ),
    );
  }
}

/// 虚线圆角框：看板列底的「添加卡片」用。
///
/// Flutter 没有现成的虚线描边，`BorderStyle.none` 只能画实线。这里自己画：
/// 虚线表达「这里可以生成内容」，实线会被当成一块已有容器。
class DeckDashedBox extends StatelessWidget {
  const DeckDashedBox({
    super.key,
    required this.child,
    this.height,
    this.radius = DeckRadius.md,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: DeckSpace.lg),
    this.color,
  });

  final Widget child;
  final double? height;
  final double radius;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final stroke = color ?? DeckPalette.border;
    final box = CustomPaint(
      painter: _DashedBorderPainter(color: stroke, radius: radius),
      child: SizedBox(
        height: height,
        child: Padding(
          padding: padding,
          child: Align(alignment: Alignment.centerLeft, child: child),
        ),
      ),
    );
    if (onTap == null) return box;
    return MouseRegion(
      cursor: DeckCursor.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: box,
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = DeckStroke.outline
      ..style = PaintingStyle.stroke;
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    // 沿路径按 [dash] 画 [gap] 留空：圆角处也能连续，不会在拐角断开。
    const dash = 4.0;
    const gap = 3.0;
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, distance + dash),
          paint,
        );
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}

/// 二级面板的页头：一条「返回 ← 标题 / 副标题」的横带 + 一条分割线。
///
/// 桌面端进二级页不整页顶掉侧栏，也不弹一个盖住内容的对话框：右栏换内容，
/// 页头给一条明确的返回。移动端另有系统返回手势，所以那边不用它。
class DeckPaneHeader extends StatelessWidget {
  const DeckPaneHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing,
    this.padding = const EdgeInsets.only(bottom: DeckSpace.lg),
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (onBack != null) ...[
                // 自带一个 24 的图标按钮：design 层的组件不该反过来依赖 widgets.dart。
                Tooltip(
                  message: context.s.back,
                  child: MouseRegion(
                    cursor: DeckCursor.click,
                    child: InkWell(
                      onTap: onBack,
                      borderRadius: DeckRadius.smAll,
                      child: SizedBox(
                        width: DeckSize.iconBtnTight,
                        height: DeckSize.iconBtnTight,
                        child: Icon(Icons.arrow_back,
                            size: 16, color: DeckPalette.sub),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: DeckSpace.xs),
              ],
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.headline,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                    color: DeckPalette.text,
                  ),
                ),
              ),
              if (sub != null) ...[
                const SizedBox(width: DeckSpace.md),
                Expanded(
                  child: Text(
                    sub,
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
          const SizedBox(height: DeckSpace.md),
          DeckHairline(color: DeckPalette.border),
        ],
      ),
    );
  }
}

/// 右侧内容区的一级页头（设计稿 01 帧的 `.head`）。
///
/// 看板、我的一天、通知、回收站共用这一个：
/// 56 高、不铺底色（跟页面同底）、标题 15 w700 和它下面一行 10 号说明组成
/// 两行标题块，右侧整组动作贴右，底下一条 `border` 分割线。
///
/// 以前这四页各写一套（13 号和 15 号两种字号、有没有图标各一套、看板那套还
/// 多铺了一层 surface 底），切页时页头会跳一下、底色也会闪。
class DeckPageHeader extends StatelessWidget {
  const DeckPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.padding = const EdgeInsets.fromLTRB(DeckSpace.section, 0, 18, 0),
    this.showBorder = true,
    this.height = DeckSize.boardHeader,
  });

  final String title;

  /// 标题下面那一行说明（看板是「5 列 · 21 张卡片」，别的页可以不传）。
  final String? subtitle;

  /// 标题前面的东西：看板是 10 的看板色点，列表页是 16 的 accent 图标。
  final Widget? leading;

  /// 右侧动作，整组贴右、彼此间距 6。
  final List<Widget> actions;

  final EdgeInsetsGeometry padding;

  /// 底下的分割线：宽度受 `DeckPageWidth` 限制时由外层自己画，这里关掉。
  final bool showBorder;

  final double height;

  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    return SizedBox(
      height: height,
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: padding,
              child: Row(
                children: [
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: DeckSpace.xl),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: DeckType.title,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                            color: DeckPalette.text,
                          ),
                        ),
                        if (sub != null)
                          Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: DeckType.micro,
                              color: DeckPalette.faint,
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (final action in actions) ...[
                    const SizedBox(width: DeckSpace.sm),
                    action,
                  ],
                ],
              ),
            ),
          ),
          if (showBorder) DeckHairline(color: DeckPalette.border),
        ],
      ),
    );
  }
}

/// 弹窗宽度三档。设计稿 11 帧：宽度是「类型」的属性，不是每个弹窗自己挑的数字。
enum DeckDialogWidth {
  /// 确认、危险确认、单行输入。
  sm(380),

  /// 单选/多选列表、表单、搜索。
  md(460),

  /// 内容型：附件预览、卡片详情、冲突列表。
  lg(720);

  const DeckDialogWidth(this.maxWidth);

  final double maxWidth;
}

/// 全站唯一弹窗结构（设计稿 11 帧）：
///
/// 头部（可选 26 圆角图标 + 标题 13/600 + 说明 11 faint + 关闭 X）→ hairline →
/// 内容区 14/16 → hairline → 底部按钮行（左侧灰色注解，右侧 `DeckButton(dense)`）。
///
/// 以前每个弹窗各写一套 `AlertDialog` 或自绘 `Dialog`：宽度散在 380/420/460/
/// 520/560/720 六个数，有的有头部线有的没有，按钮行一会儿在左一会儿在右。
/// 现在只留这一套，宽度用 [DeckDialogWidth]，按钮只传 `DeckButton`。
class DeckDialog extends StatelessWidget {
  const DeckDialog({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconTone = DeckDialogTone.accent,
    this.width = DeckDialogWidth.sm,
    this.child,
    this.note,
    this.actions = const [],
    this.onClose,
    this.maxHeightFactor = 0.82,
    this.contentPadding = const EdgeInsets.fromLTRB(
      DeckSpace.xxl,
      DeckSpace.xl,
      DeckSpace.xxl,
      DeckSpace.xl,
    ),
    this.flushContent = false,
  });

  final String title;

  /// 标题下面那一行灰字：补一句上下文，不放必读信息。
  final String? subtitle;

  /// 26 圆角的小图标。危险操作配 [DeckDialogTone.danger] 换成红底。
  final IconData? icon;
  final DeckDialogTone iconTone;

  final DeckDialogWidth width;

  /// 内容区。null 表示纯确认弹窗，内容区整段省略。
  final Widget? child;

  /// 底部按钮行左侧的灰色注解（「不可撤销」「最多 100 字」）。
  final String? note;

  /// 底部右侧按钮，按「取消 → 主动作」顺序传 `DeckButton(dense: true)`。
  final List<Widget> actions;

  /// 右上角关闭。null 表示不给关闭（必须选一个动作才能走）。
  final VoidCallback? onClose;

  /// 内容最高占屏幕的比例，超出部分内容自己滚。
  final double maxHeightFactor;

  /// 内容区内边距。列表型内容要贴边（行自己带内边距）时传 [flushContent]。
  final EdgeInsetsGeometry contentPadding;

  /// true 时内容区不带内边距，由内容自己控制（列表、预览这种）。
  final bool flushContent;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final maxWidth = width.maxWidth;
    final dialogWidth =
        (media.width - 48).clamp(280.0, maxWidth).toDouble();

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogWidth,
          maxHeight: media.height * maxHeightFactor,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: DeckPalette.surfaceHi,
            borderRadius: DeckRadius.lgAll,
            border: Border.all(color: DeckPalette.border),
            boxShadow: DeckShadow.floating,
          ),
          child: ClipRRect(
            borderRadius: DeckRadius.lgAll,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _head(context),
                DeckHairline(color: DeckPalette.border),
                if (child != null)
                  Flexible(
                    child: Padding(
                      padding: flushContent
                          ? EdgeInsets.zero
                          : contentPadding,
                      child: child,
                    ),
                  ),
                if (actions.isNotEmpty || note != null) ...[
                  DeckHairline(color: DeckPalette.border),
                  _foot(context),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _head(BuildContext context) {
    final tone = switch (iconTone) {
      DeckDialogTone.accent => DeckPalette.accent,
      DeckDialogTone.danger => DeckPalette.danger,
      DeckDialogTone.neutral => DeckPalette.sub,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, 14, DeckSpace.xl, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: tone.withValues(alpha: 0.14),
                borderRadius: DeckRadius.smAll,
              ),
              child: Icon(icon, size: 15, color: tone),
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
                  style: DeckText.label(
                    color: DeckPalette.text,
                    weight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: DeckType.caption,
                      color: DeckPalette.faint,
                      height: DeckType.line,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onClose != null)
            Padding(
              padding: const EdgeInsets.only(left: DeckSpace.sm),
              child: InkWell(
                mouseCursor: DeckCursor.click,
                borderRadius: DeckRadius.xsAll,
                onTap: onClose,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(Icons.close, size: 16, color: DeckPalette.faint),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _foot(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, DeckSpace.xl, DeckSpace.xxl, DeckSpace.xl),
      color: DeckPalette.surfaceHi,
      child: Row(
        children: [
          if (note != null)
            Expanded(
              child: Text(
                note!,
                style: TextStyle(
                  fontSize: DeckType.caption,
                  color: DeckPalette.faint,
                ),
              ),
            )
          else
            const Spacer(),
          for (final (i, action) in actions.indexed) ...[
            if (i > 0) const SizedBox(width: DeckSpace.md),
            action,
          ],
        ],
      ),
    );
  }
}

/// 内容型弹窗的外壳：外框、圆角、描边、重阴影、宽度三档，但头部由内容自己画。
///
/// 只给「内部已经有自己的页头/页签」的复杂弹窗用（现在只有卡片详情）。普通
/// 弹窗一律用 [DeckDialog]：它把头部和底部按钮行都包了，别自己拼一套。
class DeckDialogShell extends StatelessWidget {
  const DeckDialogShell({
    super.key,
    required this.child,
    this.width = DeckDialogWidth.lg,
    this.maxHeightFactor = 0.86,
  });

  final Widget child;
  final DeckDialogWidth width;
  final double maxHeightFactor;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.sizeOf(context);
    final dialogWidth = (media.width - 48).clamp(280.0, width.maxWidth).toDouble();
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: dialogWidth,
          maxHeight: media.height * maxHeightFactor,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: DeckPalette.surfaceHi,
            borderRadius: DeckRadius.lgAll,
            border: Border.all(color: DeckPalette.border),
            boxShadow: DeckShadow.floating,
          ),
          child: ClipRRect(
            borderRadius: DeckRadius.lgAll,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// 弹窗头部图标色调。
enum DeckDialogTone { accent, danger, neutral }

/// 弹窗里的一行可选项（单选 / 多选通用）。
///
/// 行高 40、14 的圈/勾、右侧可挂一句说明；整行就是点击区。
class DeckDialogOption extends StatelessWidget {
  const DeckDialogOption({
    super.key,
    required this.label,
    this.hint,
    this.detail,
    this.selected = false,
    this.multi = false,
    this.onTap,
    this.leading,
  });

  final String label;

  /// 行内第二行的小字说明（保留天数/上限那种需要解释的选项）。留空则不占位。
  final String? hint;

  /// 行右侧的浅色说明（「默认」「只看今天的」）。
  final String? detail;

  final bool selected;

  /// true 画方勾（多选），false 画圆点（单选）。
  final bool multi;

  final VoidCallback? onTap;

  /// 代替勾选圈的前置件（日历色块、头像）。
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final accent = DeckPalette.accent;
    return InkWell(
      mouseCursor: DeckCursor.click,
      borderRadius: DeckRadius.smAll,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: DeckSize.dialogOption),
        padding: const EdgeInsets.symmetric(
            horizontal: DeckSpace.md, vertical: DeckSpace.xs),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.10) : null,
          borderRadius: DeckRadius.smAll,
        ),
        child: Row(
          children: [
            if (leading != null)
              leading!
            else
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: multi ? BoxShape.rectangle : BoxShape.circle,
                  borderRadius: multi ? DeckRadius.xsAll : null,
                  border: Border.all(
                    color: selected ? accent : DeckPalette.faint,
                    width: 1.5,
                  ),
                  color: selected ? accent : null,
                ),
                child: selected
                    ? Icon(
                        multi ? Icons.check : Icons.circle,
                        size: multi ? 10 : 6,
                        color: DeckPalette.bg,
                      )
                    : null,
              ),
            const SizedBox(width: DeckSpace.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.body,
                      color: DeckPalette.text,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      height: DeckType.line,
                    ),
                  ),
                  if (hint != null && hint!.isNotEmpty)
                    Text(
                      hint!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: DeckType.micro,
                        color: DeckPalette.faint,
                        height: DeckType.line,
                      ),
                    ),
                ],
              ),
            ),
            if (detail != null) ...[
              const SizedBox(width: DeckSpace.md),
              Text(
                detail!,
                style: TextStyle(
                  fontSize: DeckType.caption,
                  color: DeckPalette.faint,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
