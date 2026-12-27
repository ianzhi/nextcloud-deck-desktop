// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../components.dart';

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
