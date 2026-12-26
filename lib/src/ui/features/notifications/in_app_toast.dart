// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/in_app_notice.dart';
import 'package:flutter_nc_deck/src/core/local_reminders.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';

/// 应用内通知的那叠小卡：贴在窗口右上角（手机上贴顶部），像系统通知一样堆着。
///
/// 它不拦任何操作：整块 `IgnorePointer` 只在真有卡时打开，而且卡片本身只占
/// 右上角一小块；点卡片进对应位置，点 × 立刻收掉。
class InAppToastHost extends ConsumerWidget {
  const InAppToastHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notices = ref.watch(inAppNoticeProvider);
    if (notices.isEmpty) return const SizedBox.shrink();
    final compact = isCompactWidth(context);
    final width = compact ? MediaQuery.sizeOf(context).width - 24 : 340.0;

    void open(InAppNotice notice) {
      ref.read(inAppNoticeProvider.notifier).dismiss(notice.id);
      switch (notice.action) {
        case InAppNoticeAction.card:
          final boardId = notice.boardId;
          final cardId = notice.cardId;
          if (boardId == null || cardId == null) return;
          ref.read(panelViewProvider.notifier).state = PanelView.board;
          ref.read(notificationTapProvider.notifier).state =
              NotificationTarget(boardId: boardId, cardId: cardId);
        case InAppNoticeAction.myDay:
          ref.read(panelViewProvider.notifier).state = PanelView.myDay;
        case InAppNoticeAction.settings:
          ref.read(panelViewProvider.notifier).state = PanelView.settings;
        case InAppNoticeAction.none:
          break;
      }
    }

    return Positioned(
      top: 12,
      right: 12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final notice in notices)
            Padding(
              padding: const EdgeInsets.only(bottom: DeckSpace.md),
              child: _NoticeCard(
                notice: notice,
                width: width,
                onTap: notice.action == InAppNoticeAction.none
                    ? null
                    : () => open(notice),
                onClose: () =>
                    ref.read(inAppNoticeProvider.notifier).dismiss(notice.id),
              ),
            ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.notice,
    required this.width,
    required this.onTap,
    required this.onClose,
  });

  final InAppNotice notice;
  final double width;
  final VoidCallback? onTap;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      width: width,
      radius: DeckRadius.lg,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      // 比普通面板重一档的阴影：它是浮在内容之上的临时层，不该看着像页面里
      // 又一张卡片。
      shadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.28),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.notifications_active,
                size: 15, color: DeckPalette.accent),
          ),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  notice.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.body,
                    height: DeckType.line,
                    fontWeight: FontWeight.w600,
                    color: DeckPalette.text,
                  ),
                ),
                if (notice.body.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    notice.body,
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
          const SizedBox(width: DeckSpace.xs),
          Tooltip(
            message: context.s.close,
            child: MouseRegion(
              cursor: DeckCursor.click,
              child: InkWell(
                onTap: onClose,
                borderRadius: DeckRadius.smAll,
                child: SizedBox(
                  width: DeckSize.iconBtnTight,
                  height: DeckSize.iconBtnTight,
                  child: Icon(Icons.close, size: 13, color: DeckPalette.faint),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
