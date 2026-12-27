// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../components.dart';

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
