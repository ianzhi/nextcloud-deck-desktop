// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:material_ui/material_ui.dart';

/// 顶部横幅：连接失败、冲突提示等。
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      color: DeckPalette.danger.withValues(alpha: 0.14),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 15, color: DeckPalette.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style:
                  TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 15),
            color: DeckPalette.sub,
            splashRadius: 16,
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}

/// 凭证失效横幅：整个账号不能用时的唯一提示。
///
/// 和 [ErrorBanner] 的两点不同是有意的：
/// - 不给关闭按钮。这条说的是「不重新登录，之后每个操作都会失败」，随手关掉
///   只会让用户继续撞 401；
/// - 整条可点，点一下直接去账号页重登（宽屏是设置页的账号组）。
class SignedOutBanner extends StatelessWidget {
  const SignedOutBanner({
    super.key,
    required this.message,
    required this.onSignIn,
  });

  final String message;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onSignIn,
        behavior: HitTestBehavior.opaque,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
          color: DeckPalette.warn.withValues(alpha: 0.14),
          child: Row(
            children: [
              Icon(Icons.lock_outline, size: 15, color: DeckPalette.warn),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    fontSize: DeckType.body,
                    color: DeckPalette.text,
                  ),
                ),
              ),
              Text(
                context.s.authExpiredAction,
                style: TextStyle(
                  fontSize: DeckType.body,
                  color: DeckPalette.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 紧凑的图标按钮，工具栏和列头都用它。
class IconBtn extends StatelessWidget {
  const IconBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.size = 16,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;

  /// null 表示用当前主题的次要文字色（亮暗主题不同，所以不能做成默认值）。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? DeckPalette.sub;
    // 触屏没有鼠标的精确度，16px 的图标配 5px 内边距只有 26px 热区，太难点中。
    final pad = isTouchPlatform(context) ? 8.0 : 5.0;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        mouseCursor: DeckCursor.click,
        borderRadius: DeckRadius.smAll,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Icon(icon,
              size: size, color: onTap == null ? DeckPalette.faint : tint),
        ),
      ),
    );
  }
}

/// 到期日小标签。过期用红色；已完成的卡不再标红。
class DueChip extends StatelessWidget {
  const DueChip({super.key, required this.due, this.done = false});

  final DateTime due;

  /// 卡片已完成时只当参考信息，不提示过期。
  final bool done;

  @override
  Widget build(BuildContext context) {
    final overdue = !done && due.isBefore(DateTime.now());
    final today = DateTime.now();
    final isToday = due.year == today.year &&
        due.month == today.month &&
        due.day == today.day;
    final label = isToday ? context.s.chipToday : '${due.month}/${due.day}';
    final color = overdue
        ? DeckPalette.danger
        : (done ? DeckPalette.faint : DeckPalette.sub);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: DeckRadius.xsAll,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule, size: 10, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: DeckType.micro,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// 已完成：绿色勾 + 「完成」，和 [DueChip] 同一套小胶囊样式。
class DoneChip extends StatelessWidget {
  const DoneChip({super.key, this.at});

  /// 完成时间；有就给个 hover 提示，没有也照常显示。
  final DateTime? at;

  @override
  Widget build(BuildContext context) {
    final color = DeckPalette.ok;
    final when = at;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: DeckRadius.xsAll,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_outline, size: 10, color: color),
          const SizedBox(width: 4),
          Text(context.s.chipDone,
              style: TextStyle(
                fontSize: DeckType.micro,
                fontWeight: FontWeight.w600,
                color: color,
              )),
        ],
      ),
    );
    if (when == null) return chip;
    return Tooltip(
      message: context.s.doneAt(
          '${when.year}/${when.month}/${when.day} ${when.hour.toString().padLeft(2, '0')}:${when.minute.toString().padLeft(2, '0')}'),
      child: chip,
    );
  }
}

/// 卡片上的标签条：一条条 14×4 的彩色短杠。
///
/// 不用「彩色小胶囊 + 标签名」：标签名一多，卡片底部那行就被撑成两行，
/// 而标签在列表里只起「这张卡属于哪几类」的作用，名字点开卡片再看更合适。
/// 短杠之间 4 的间距，最多 6 条（再多并成一条淡灰的「还有」）。
class LabelDots extends StatelessWidget {
  const LabelDots({super.key, required this.labels, this.max = 6});

  final List<DeckLabel> labels;
  final int max;

  @override
  Widget build(BuildContext context) {
    if (labels.isEmpty) return const SizedBox.shrink();
    final shown = labels.take(max).toList();
    return Wrap(
      spacing: 4,
      runSpacing: 3,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final label in shown)
          Tooltip(
            message: label.title,
            child: Container(
              width: 14,
              height: 4,
              decoration: BoxDecoration(
                color: label.uiColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
      ],
    );
  }
}

/// 空状态占位。
class EmptyHint extends StatelessWidget {
  const EmptyHint({
    super.key,
    required this.icon,
    required this.title,
    this.detail,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: DeckPalette.faint),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: DeckType.label,
                fontWeight: FontWeight.w600,
                color: DeckPalette.text,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style:
                    TextStyle(fontSize: DeckType.body, color: DeckPalette.sub),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 14),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// 小号的实心按钮，用于「新建」「保存」这类主操作。
/// 现在只是 [DeckButton] 的一层兼容包装，样式统一在组件层里。
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.busy = false,
    this.dense = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;
  final bool dense;

  /// 撑满父容器宽度（表单、卡片底部的主操作）。宽度只由容器决定，
  /// 调用方不要在外面套 SizedBox(width: …) 写死。
  final bool expand;

  @override
  Widget build(BuildContext context) {
    return DeckButton(
      label: label,
      onTap: onTap,
      icon: icon,
      busy: busy,
      dense: dense,
      expand: expand,
    );
  }
}

/// 相对时间：刚刚 / 12 分钟前 / 3 小时前 / 5 天前 / 3/14。
String formatRelative(DateTime? time, {DeckStrings? strings}) {
  if (time == null) return '';
  final s = strings ?? DeckStrings.current;
  final diff = DateTime.now().difference(time);
  if (diff.inSeconds < 60) return s.justNow;
  if (diff.inMinutes < 60) return s.minutesAgo(diff.inMinutes);
  if (diff.inHours < 24) return s.hoursAgo(diff.inHours);
  if (diff.inDays < 7) return s.daysAgo(diff.inDays);
  return '${time.month}/${time.day}';
}
