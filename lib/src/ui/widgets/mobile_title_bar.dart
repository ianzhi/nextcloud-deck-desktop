// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// 移动端标题栏。
///
/// 自己吃掉状态栏 inset 并铺 surface 色，刘海和栏本身连成一片，滚动内容从
/// 栏下面穿过而不是从状态栏底下开始。尺寸和排版跟随平台，贴近系统原生：
///
/// - iOS：44 高、17 号半粗标题居中，左右动作各占一侧，底部发丝线；
/// - Android（Material 3）：56 高、22 号标题左对齐紧跟前置按钮，无分割线。
class MobileTitleBar extends StatelessWidget {
  const MobileTitleBar({
    super.key,
    required this.title,
    this.leading,
    this.accent,
    this.subtitle,
    this.actions = const [],
    this.border,
    this.onTitleTap,
  });

  final String title;

  /// 左侧按钮（汉堡、返回等）。
  final Widget? leading;

  /// 标题前的色点（看板用它的颜色），原生标题栏没有这块，用来标识看板。
  final Color? accent;

  /// 标题下方的次要文字。
  final String? subtitle;

  final List<Widget> actions;

  /// 是否画底部发丝线；不传时 iOS 画、Android 不画。
  final bool? border;

  /// 点标题。手机上用来直接弹出看板切换层（标题后面会跟一个下拉箭头）。
  final VoidCallback? onTitleTap;

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    final ios =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    final hairline = border ?? ios;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        border: hairline
            ? Border(bottom: BorderSide(color: DeckPalette.border, width: 0.5))
            : null,
      ),
      child: SafeArea(
        top: true,
        bottom: false,
        left: false,
        right: false,
        child: SizedBox(
          height: ios ? 44 : 56,
          child: ios
              ? _CupertinoLayout(
                  title: title,
                  subtitle: subtitle,
                  accent: accent,
                  leading: leading,
                  actions: actions,
                  onTitleTap: onTitleTap,
                )
              : _MaterialLayout(
                  title: title,
                  subtitle: subtitle,
                  accent: accent,
                  leading: leading,
                  actions: actions,
                  onTitleTap: onTitleTap,
                ),
        ),
      ),
    );
  }
}

/// iOS 版：标题真正居中，左右各让出按钮宽度，避免文字压住图标。
class _CupertinoLayout extends StatelessWidget {
  const _CupertinoLayout({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.leading,
    required this.actions,
    this.onTitleTap,
  });

  final String title;
  final String? subtitle;
  final Color? accent;
  final Widget? leading;
  final List<Widget> actions;
  final VoidCallback? onTitleTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 44),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTitleTap,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (accent != null) ...[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                            color: DeckPalette.text,
                          ),
                        ),
                      ),
                      if (onTitleTap != null)
                        Icon(Icons.arrow_drop_down,
                            size: 20, color: DeckPalette.faint),
                    ],
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: DeckPalette.faint),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (leading != null)
          Positioned(
              left: 4, top: 0, bottom: 0, child: Center(child: leading!)),
        if (actions.isNotEmpty)
          Positioned(
            right: 4,
            top: 0,
            bottom: 0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [for (final a in actions) Center(child: a)],
            ),
          ),
      ],
    );
  }
}

/// Material 3 版：标题左对齐，紧跟前置按钮，动作靠右。
class _MaterialLayout extends StatelessWidget {
  const _MaterialLayout({
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.leading,
    required this.actions,
    this.onTitleTap,
  });

  final String title;
  final String? subtitle;
  final Color? accent;
  final Widget? leading;
  final List<Widget> actions;
  final VoidCallback? onTitleTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (leading != null) leading! else const SizedBox(width: 16),
        if (accent != null) ...[
          const SizedBox(width: 8),
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTitleTap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w500,
                          color: DeckPalette.text,
                        ),
                      ),
                    ),
                    if (onTitleTap != null)
                      Icon(Icons.arrow_drop_down,
                          size: 20, color: DeckPalette.faint),
                  ],
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: DeckPalette.faint),
                  ),
              ],
            ),
          ),
        ),
        ...actions,
        const SizedBox(width: 4),
      ],
    );
  }
}

/// 原生标题栏里的动作按钮：图标放大到 24，热区仍然够大。
class TitleBarAction extends StatelessWidget {
  const TitleBarAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  /// 主色图标（如唤出抽屉的菜单键），默认用次要文字色。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconBtn(
      icon: icon,
      tooltip: tooltip,
      onTap: onTap,
      size: 24,
      color: color,
    );
  }
}
