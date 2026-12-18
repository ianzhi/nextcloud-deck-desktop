// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../core/models.dart';
import 'theme.dart';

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
      color: DeckPalette.danger.withOpacity(0.14),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 15, color: DeckPalette.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: DeckPalette.text),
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
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(icon, size: size, color: onTap == null ? DeckPalette.faint : tint),
        ),
      ),
    );
  }
}

/// 到期日小标签。过期用红色。
class DueChip extends StatelessWidget {
  const DueChip({super.key, required this.due});

  final DateTime due;

  @override
  Widget build(BuildContext context) {
    final overdue = due.isBefore(DateTime.now());
    final today = DateTime.now();
    final isToday = due.year == today.year &&
        due.month == today.month &&
        due.day == today.day;
    final label = isToday
        ? '今天'
        : '${due.month}/${due.day}';
    final color = overdue ? DeckPalette.danger : DeckPalette.sub;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.schedule, size: 10, color: color),
          const SizedBox(width: 3),
          Text(label, style: TextStyle(fontSize: 10, color: color)),
        ],
      ),
    );
  }
}

/// 卡片上的标签条：几个彩点 + （有名字的）标签名。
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
      children: [
        for (final label in shown)
          Tooltip(
            message: label.title,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: label.uiColor.withOpacity(0.18),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: label.uiColor.withOpacity(0.55)),
              ),
              child: Text(
                label.title,
                style: TextStyle(fontSize: 9.5, color: label.uiColor),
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
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: DeckPalette.text,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: DeckPalette.sub),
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
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.busy = false,
    this.dense = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    return FilledButton(
      onPressed: enabled ? onTap : null,
      style: FilledButton.styleFrom(
        backgroundColor: DeckPalette.accent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: DeckPalette.surfaceHi,
        disabledForegroundColor: DeckPalette.faint,
        padding: dense
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 0)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        minimumSize: dense ? const Size(0, 30) : const Size(0, 40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: TextStyle(
          fontSize: dense ? 12 : 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: busy
          ? SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(strokeWidth: 1.8, color: DeckPalette.sub),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: dense ? 13 : 15),
                  const SizedBox(width: 5),
                ],
                Text(label),
              ],
            ),
    );
  }
}

/// 相对时间：刚刚 / 12 分钟前 / 3 小时前 / 5 天前 / 3/14。
String formatRelative(DateTime? time) {
  if (time == null) return '';
  final diff = DateTime.now().difference(time);
  if (diff.inSeconds < 60) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';
  if (diff.inDays < 7) return '${diff.inDays} 天前';
  return '${time.month}/${time.day}';
}
