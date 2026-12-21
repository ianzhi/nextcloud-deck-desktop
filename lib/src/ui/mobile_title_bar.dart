// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'design/tokens.dart';
import 'theme.dart';

/// 移动端标题栏。
///
/// 和桌面端内联的看板头不同，这是一条真正贴在状态栏下面的栏：自己吃掉
/// 状态栏 inset 并铺 surface 色，所以刘海/状态栏和栏本身连成一片，滚动内容
/// 从栏下面穿过而不是从状态栏底下开始。
class MobileTitleBar extends StatelessWidget {
  const MobileTitleBar({
    super.key,
    required this.title,
    this.leading,
    this.accent,
    this.actions = const [],
    this.border = true,
  });

  final String title;

  /// 左侧按钮（汉堡、返回等）。
  final Widget? leading;

  /// 标题前的小色块，看板用它的颜色。
  final Color? accent;

  final List<Widget> actions;

  final bool border;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        border: border
            ? Border(bottom: BorderSide(color: DeckPalette.border))
            : null,
      ),
      child: SafeArea(
        top: true,
        bottom: false,
        left: false,
        right: false,
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              if (leading != null) leading!,
              if (accent != null) ...[
                const SizedBox(width: 8),
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: DeckRadius.xsAll,
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.title,
                    fontWeight: FontWeight.w700,
                    color: DeckPalette.text,
                  ),
                ),
              ),
              ...actions,
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}
