// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/in_app_notice.dart';
import 'package:flutter_nc_deck/src/core/local_reminders.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/in_app_notice_center.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';

/// 应用内通知的那叠小卡：贴在窗口右上角（手机上贴顶部），像系统通知一样堆着。
///
/// 三条以内直接摞着；再多就折成一条「还有 N 条通知」，点开是完整列表
/// （展开期间不会自己消失，收起后重新计时）。
class InAppToastHost extends ConsumerStatefulWidget {
  const InAppToastHost({super.key});

  @override
  ConsumerState<InAppToastHost> createState() => _InAppToastHostState();
}

class _InAppToastHostState extends ConsumerState<InAppToastHost> {
  bool _expanded = false;

  void _setExpanded(bool value) {
    if (_expanded == value) return;
    setState(() => _expanded = value);
    ref.read(inAppNoticeProvider.notifier).hold = value;
  }

  void _open(InAppNotice notice) {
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

  @override
  Widget build(BuildContext context) {
    final notices = ref.watch(inAppNoticeProvider);
    if (notices.isEmpty) {
      // 全部消失（含被用户清空）时，展开态要跟着复位，不然下次会直接弹面板。
      if (_expanded) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _setExpanded(false);
        });
      }
      return const SizedBox.shrink();
    }

    final compact = isCompactWidth(context);
    final width = compact ? MediaQuery.sizeOf(context).width - 24 : 340.0;
    // 最新的一条在最上面。
    final newestFirst = notices.reversed.toList(growable: false);
    final visible = newestFirst.take(InAppNoticeCenter.maxVisible).toList();
    final hidden = newestFirst.length - visible.length;

    Widget card(InAppNotice notice) => Padding(
          padding: const EdgeInsets.only(bottom: DeckSpace.md),
          child: _NoticeCard(
            notice: notice,
            width: width,
            onTap: notice.action == InAppNoticeAction.none
                ? null
                : () => _open(notice),
            onClose: () =>
                ref.read(inAppNoticeProvider.notifier).dismiss(notice.id),
          ),
        );

    return Positioned(
      top: 12,
      right: 12,
      child: SizedBox(
        width: width,
        child: _expanded
            ? _NoticePanel(
                notices: newestFirst,
                width: width,
                onOpen: _open,
                onClose: (id) =>
                    ref.read(inAppNoticeProvider.notifier).dismiss(id),
                onCollapse: () => _setExpanded(false),
                onDismissAll: () {
                  ref.read(inAppNoticeProvider.notifier).dismissAll();
                  _setExpanded(false);
                },
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final notice in visible) card(notice),
                  if (hidden > 0)
                    _CollapsedBar(
                      width: width,
                      hidden: hidden,
                      onTap: () => _setExpanded(true),
                    ),
                ],
              ),
      ),
    );
  }
}

/// 折叠条：只露「还有 N 条通知」和一个小箭头。
class _CollapsedBar extends StatelessWidget {
  const _CollapsedBar({
    required this.width,
    required this.hidden,
    required this.onTap,
  });

  final double width;
  final int hidden;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      width: width,
      radius: DeckRadius.md,
      color: DeckPalette.surface,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      onTap: onTap,
      child: Row(
        children: [
          Icon(Icons.notifications_none,
              size: 14, color: DeckPalette.sub),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Text(
              context.s.noticesMore(hidden),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
            ),
          ),
          Icon(Icons.expand_more, size: 15, color: DeckPalette.faint),
        ],
      ),
    );
  }
}

/// 展开面板：完整列表，滚得动，点哪条去哪，清空/收起在顶上。
class _NoticePanel extends StatelessWidget {
  const _NoticePanel({
    required this.notices,
    required this.width,
    required this.onOpen,
    required this.onClose,
    required this.onCollapse,
    required this.onDismissAll,
  });

  final List<InAppNotice> notices;
  final double width;
  final void Function(InAppNotice) onOpen;
  final void Function(int) onClose;
  final VoidCallback onCollapse;
  final VoidCallback onDismissAll;

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.62;
    return DeckSurface(
      width: width,
      radius: DeckRadius.lg,
      padding: EdgeInsets.zero,
      shadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.30),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 6),
              child: Row(
                children: [
                  Text(
                    context.s.notifications,
                    style: TextStyle(
                      fontSize: DeckType.caption,
                      fontWeight: FontWeight.w600,
                      color: DeckPalette.sub,
                    ),
                  ),
                  const Spacer(),
                  _PanelAction(
                    label: context.s.noticesCollapse,
                    onTap: onCollapse,
                  ),
                  _PanelAction(label: context.s.close, onTap: onDismissAll),
                ],
              ),
            ),
            const DeckHairline(),
            Flexible(
              child: Scrollbar(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  shrinkWrap: true,
                  itemCount: notices.length,
                  itemBuilder: (context, index) {
                    final notice = notices[index];
                    return _NoticeCard(
                      notice: notice,
                      width: width - 16,
                      flat: true,
                      onTap: notice.action == InAppNoticeAction.none
                          ? null
                          : () => onOpen(notice),
                      onClose: () => onClose(notice.id),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelAction extends StatelessWidget {
  const _PanelAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: MouseRegion(
        cursor: DeckCursor.click,
        child: InkWell(
          onTap: onTap,
          borderRadius: DeckRadius.smAll,
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: DeckSpace.sm, vertical: DeckSpace.xs),
            child: Text(
              label,
              style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
            ),
          ),
        ),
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
    this.flat = false,
  });

  final InAppNotice notice;
  final double width;
  final VoidCallback? onTap;
  final VoidCallback onClose;

  /// 展开面板里：不再各自描边+阴影，只留一条分隔感。
  final bool flat;

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      width: width,
      radius: DeckRadius.lg,
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      color: flat ? DeckPalette.surface : null,
      // 比普通面板重一档的阴影：它是浮在内容之上的临时层，不该看着像页面里
      // 又一张卡片。
      shadow: flat
          ? null
          : [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
      margin: flat ? const EdgeInsets.only(bottom: DeckSpace.sm) : null,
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
