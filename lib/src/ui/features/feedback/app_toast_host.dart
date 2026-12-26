// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/app_feedback.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';

/// 提示（操作结果）的唯一落点：窗口顶部正中，一次一条。
///
/// 和右上角那叠通知分开：这里只说自己刚做过什么，看完就消失，
/// 不带跳转、不叠加、也不挡内容——整块只在有条时占那一小块。
class AppToastHost extends ConsumerWidget {
  const AppToastHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final toast = ref.watch(feedbackProvider);
    final compact = isCompactWidth(context);
    final maxWidth = compact
        ? MediaQuery.sizeOf(context).width - 32
        : 420.0;

    return Positioned(
      top: DeckSpace.sm,
      left: 0,
      right: 0,
      child: IgnorePointer(
        // 有提示时才吃点击（点一下可提前收掉），没有时完全不参与命中测试。
        ignoring: toast == null,
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, -0.25),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: toast == null
                ? const SizedBox.shrink()
                : _ToastCard(
                    key: ValueKey(toast.id),
                    toast: toast,
                    maxWidth: maxWidth,
                    onTap: () =>
                        ref.read(feedbackProvider.notifier).dismiss(toast.id),
                  ),
          ),
        ),
      ),
    );
  }
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({
    super.key,
    required this.toast,
    required this.maxWidth,
    required this.onTap,
  });

  final AppToast toast;
  final double maxWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (toast.tone) {
      FeedbackTone.success => (Icons.check_circle, DeckPalette.ok),
      FeedbackTone.error => (Icons.error_outline, DeckPalette.danger),
      FeedbackTone.info => (Icons.info_outline, DeckPalette.accent),
    };

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: DeckSurface(
        radius: DeckRadius.lg,
        color: DeckPalette.surfaceHi,
        padding: const EdgeInsets.fromLTRB(12, 9, 14, 9),
        // 它浮在页面之上、又是瞬时的，阴影要比普通卡片重一档才分得开。
        shadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.30),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
        onTap: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 15, color: color),
            ),
            const SizedBox(width: DeckSpace.md),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    toast.text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.body,
                      height: DeckType.line,
                      color: DeckPalette.text,
                    ),
                  ),
                  if (toast.detail.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      toast.detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: DeckType.caption,
                        color: DeckPalette.sub,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
