// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/local_reminders.dart'
    show NotificationTarget;
import 'package:flutter_nc_deck/src/core/notification_inbox.dart';
import 'package:flutter_nc_deck/src/core/platform.dart' show isDesktopPlatform;
import 'package:flutter_nc_deck/src/core/server_notifications.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/notification_inbox_state.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/unread_badge.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 划掉一条通知：本地先删（界面立刻干净），再尽力删服务器那条。
///
/// 服务器的删除失败不影响本地结果——通知不是业务数据，删不掉最多下次同步
/// 又冒出来一次；离线时不排队重放（通知有自己的同步节奏，排队反而会积压）。
Future<void> _dismiss(WidgetRef ref, int id) async {
  await ref.read(notificationInboxProvider.notifier).remove(id);
  final client = ref.read(deckClientProvider);
  if (client == null) return;
  try {
    await client.deleteNotification(id);
  } catch (_) {
    // 忽略：可能是离线，也可能服务器早就删了。
  }
}

/// 应用内的通知列表。
///
/// 系统通知划掉就没了，服务器那边也只留 7 天；这里留一份本地副本，随时能翻。
/// 点一条：能解析出卡片就直接跳过去，否则按应用给的链接用浏览器打开。
class NotificationsView extends ConsumerWidget {
  const NotificationsView({super.key});

  Future<void> _open(
      BuildContext context, WidgetRef ref, InboxEntry entry) async {
    await ref.read(notificationInboxProvider.notifier).markRead(entry.id);
    if (!context.mounted) return;
    final target = cardLinkTarget(entry.note.link);
    if (target != null) {
      // 复用系统通知那条跳转：切看板 → 找卡 → 打开详情。
      ref.read(notificationTapProvider.notifier).state = NotificationTarget(
        boardId: target.$1,
        cardId: target.$2,
      );
      return;
    }
    final link = entry.note.link;
    if (link != null && link.isNotEmpty) {
      await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(notificationInboxProvider);
    final settings = ref.watch(settingsProvider).valueOrNull;
    final off = settings != null && !settings.serverNotifications;
    final compact = isCompactWidth(context);

    final Widget body;
    if (inbox.loading) {
      body = const Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    } else if (inbox.entries.isEmpty) {
      body = EmptyHint(
        icon: Icons.notifications_none,
        title: context.s.notificationsEmpty,
        detail: off
            ? context.s.notificationsOffHint
            : context.s.notificationsEmptyDetail,
      );
    } else {
      final rows = ref.watch(notificationRowsProvider);
      // 「等你处理」和已读是两回事：看过不代表处理了，动作没点之前一直算待办；
      // 点过动作的那条按钮已经锁上，也不再计数。
      final pending = inbox.pending;
      body = RefreshIndicator(
        onRefresh: () async {
          await ref.read(serverNotificationServiceProvider).refreshNow();
        },
        child: DeckPageWidth(
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: DeckSpace.listPage,
            // 第 0 项是页面级摘要（有询问式通知时才加）：询问式条目混在时间流
            // 里很容易被划过去，顶部点一下就当定位提示。
            itemCount: rows.length + (pending > 0 ? 1 : 0),
            itemBuilder: (context, index) {
              if (pending > 0 && index == 0) {
                return _PendingHint(count: pending);
              }
              // 每行一个 item：以前一个 item 就是一整天，一天几十条时第一帧
              // 要把当天的行全建完；现在滚到哪儿建哪儿。
              final row = rows[index - (pending > 0 ? 1 : 0)];
              return switch (row) {
                _DayHeaderRow(:final day) => _DayLabel(day: day),
                _EntryRow(:final entry) => _NotificationRow(
                    entry: entry, onOpen: (e) => _open(context, ref, e)),
              };
            },
          ),
        ),
      );
    }

    void markAllRead() =>
        ref.read(notificationInboxProvider.notifier).markAllRead();
    Future<void> refresh() =>
        ref.read(serverNotificationServiceProvider).refreshNow();

    // 同一个操作在两种页头里各用一个组件：MobileTitleBar 收 TitleBarAction
    // （24 号，触屏好点），桌面 DeckPageHeader 收 IconBtn（16 号，与看板页、
    // 我的一天一致）。别把 TitleBarAction 塞进桌面页头，那会让刷新图标比
    // 别的页面大一圈。
    final actions = <Widget>[
      if (inbox.unread > 0)
        TitleBarAction(
          icon: Icons.done_all,
          tooltip: context.s.markAllRead,
          onTap: markAllRead,
        ),
      TitleBarAction(
        icon: Icons.refresh,
        tooltip: context.s.refreshBoards,
        onTap: refresh,
      ),
    ];

    if (compact) {
      return Column(
        children: [
          MobileTitleBar(
            title: context.s.notifications,
            subtitle: inbox.unread > 0 ? '${inbox.unread}' : null,
            leading: TitleBarAction(
              icon: Icons.menu,
              tooltip: context.s.boards,
              color: DeckPalette.text,
              onTap: () => ref.read(sidebarDrawerProvider.notifier).state =
                  !ref.read(sidebarDrawerProvider),
            ),
            actions: actions,
          ),
          if (off) _OffBar(text: context.s.notificationsOffHint),
          Expanded(child: body),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 页头跟内容一起受「内容宽度」约束：定了宽，标题和列表左边缘才对得上。
        DeckPageWidth(
          child: DeckPageHeader(
            title: context.s.notifications,
            subtitle: null,
            leading: Icon(Icons.notifications_none,
                size: 16, color: DeckPalette.accent),
            padding:
                const EdgeInsets.fromLTRB(DeckSpace.xxl, 0, DeckSpace.xxl, 0),
            actions: [
              if (inbox.unread > 0) ...[
                UnreadBadge(count: inbox.unread),
                IconBtn(
                  icon: Icons.done_all,
                  tooltip: context.s.markAllRead,
                  onTap: markAllRead,
                ),
              ],
              IconBtn(
                icon: Icons.refresh,
                tooltip: context.s.refreshBoards,
                onTap: refresh,
              ),
            ],
          ),
        ),
        Expanded(child: body),
      ],
    );
  }
}

class _OffBar extends StatelessWidget {
  const _OffBar({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: DeckPalette.warn.withValues(alpha: 0.12),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Text(
        text,
        style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.warn),
      ),
    );
  }
}

/// 扁平行：日期头 + 每条通知。
///
/// 分组的语义没变（按天聚、天与天之间插日期头），只是把「一天一个 item」
/// 拆成「一行一个 item」，ListView 才真的只建看得见的那几行。
sealed class _InboxRow {
  const _InboxRow();
}

class _DayHeaderRow extends _InboxRow {
  const _DayHeaderRow(this.day);

  final DateTime day;
}

class _EntryRow extends _InboxRow {
  const _EntryRow(this.entry);

  final InboxEntry entry;
}

/// entries 变了才重算分组与扁平化：以前是在 build 里每次重跑一遍。
final notificationRowsProvider = Provider<List<_InboxRow>>((ref) {
  final entries = ref.watch(notificationInboxProvider.select((s) => s.entries));
  final rows = <_InboxRow>[];
  for (final group in groupByDay(entries)) {
    rows.add(_DayHeaderRow(group.day));
    for (final entry in group.entries) {
      rows.add(_EntryRow(entry));
    }
  }
  return rows;
});

/// 一天一条日期头（今天 / 昨天 / 具体日期）。
class _DayLabel extends StatelessWidget {
  const _DayLabel({required this.day});

  final DateTime day;

  String _label(BuildContext context, DateTime day, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return context.s.notificationToday;
    if (diff == 1) return context.s.notificationYesterday;
    return MaterialLocalizations.of(context).formatShortDate(day);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, DeckSpace.lg, 0, DeckSpace.sm),
      child: Text(
        _label(context, day, now),
        style: TextStyle(
          fontSize: DeckType.caption,
          fontWeight: FontWeight.w700,
          color: DeckPalette.sub,
        ),
      ),
    );
  }
}

/// 列表顶部那行「有 N 条在等你处理」。
class _PendingHint extends StatelessWidget {
  const _PendingHint({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: DeckSpace.xs, bottom: DeckSpace.xs),
      child: Row(
        children: [
          Icon(Icons.pending_actions, size: 14, color: DeckPalette.accent),
          const SizedBox(width: DeckSpace.sm),
          Expanded(
            child: Text(
              context.s.notificationPending(count),
              style: TextStyle(
                fontSize: DeckType.caption,
                color: DeckPalette.sub,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 一条通知上的动作行（接受 / 拒绝 / 在浏览器打开）。
///
/// 只有服务端给了 `actions` 才有这一行。在应用内能直接发的（GET/POST/DELETE
/// 指向通知接口）就地发；需要浏览器或带参数的交给系统浏览器。成功后服务端已经
/// 把这条通知撤了，本地只把它标成「已处理」——按钮锁上、条目留着回看。
class _NotificationActions extends ConsumerStatefulWidget {
  const _NotificationActions({required this.entry, required this.onDone});

  final InboxEntry entry;

  /// 动作执行成功：把这条标成已处理（不删除）。
  final Future<void> Function() onDone;

  @override
  ConsumerState<_NotificationActions> createState() =>
      _NotificationActionsState();
}

class _NotificationActionsState extends ConsumerState<_NotificationActions> {
  String? _busy;

  bool get _working => _busy != null;

  Future<void> _run(NotificationAction action) async {
    if (_working) return;
    // 浏览器型动作也先锁住：点过一次就不再重复开窗口。
    if (action.needsBrowser) {
      await widget.onDone();
      if (!mounted) return;
      final client = ref.read(deckClientProvider);
      final raw = action.link.trim();
      final url = raw.startsWith('http')
          ? raw
          : '${client?.baseUrl ?? ''}${raw.startsWith('/') ? '' : '/'}$raw';
      if (url.isNotEmpty) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
      return;
    }
    final client = ref.read(deckClientProvider);
    if (client == null) return;
    setState(() => _busy = action.label);
    try {
      await client.executeNotificationAction(action);
      if (!mounted) return;
      await widget.onDone();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = null);
      context.toastError(context.s.notificationActionFailed('$e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final actions = entry.note.actions;
    if (actions.isEmpty) return const SizedBox.shrink();
    // 处理过的只留一行灰字：让用户知道这条已经点了，也顺手告诉什么时候点的。
    if (entry.handled) {
      return Container(
        padding: const EdgeInsets.only(top: DeckSpace.md),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: DeckPalette.border)),
        ),
        child: Row(
          children: [
            Icon(Icons.check_circle_outline,
                size: 13, color: DeckPalette.faint),
            const SizedBox(width: DeckSpace.sm),
            Text(
              entry.handledAt == null
                  ? context.s.notificationHandled
                  : context.s
                      .notificationHandledAt(formatRelative(entry.handledAt!)),
              style: TextStyle(
                fontSize: DeckType.micro,
                color: DeckPalette.faint,
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.only(top: DeckSpace.md),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: DeckPalette.border)),
      ),
      child: Row(
        children: [
          for (final action in actions) ...[
            DeckButton(
              label: action.label,
              kind: action.primary
                  ? DeckButtonKind.primary
                  : action.type == 'DELETE'
                      ? DeckButtonKind.secondary
                      : DeckButtonKind.ghost,
              tint: action.type == 'DELETE' ? DeckPalette.danger : null,
              dense: true,
              busy: _busy == action.label,
              onTap: _working ? null : () => _run(action),
            ),
            const SizedBox(width: DeckSpace.md),
          ],
          if (_working)
            Text(
              context.s.notificationProcessing,
              style: TextStyle(
                fontSize: DeckType.micro,
                color: DeckPalette.faint,
              ),
            ),
        ],
      ),
    );
  }
}

class _NotificationRow extends ConsumerStatefulWidget {
  const _NotificationRow({required this.entry, required this.onOpen});

  final InboxEntry entry;
  final void Function(InboxEntry entry) onOpen;

  @override
  ConsumerState<_NotificationRow> createState() => _NotificationRowState();
}

class _NotificationRowState extends ConsumerState<_NotificationRow> {
  bool _hover = false;

  /// 右键菜单：桌面上唯一的「删除」入口之一（另一个是 hover 出来的垃圾桶）。
  Future<void> _contextMenu(BuildContext context, Offset global) async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final picked = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        global & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      color: DeckPalette.surfaceHi,
      shape: RoundedRectangleBorder(
        borderRadius: DeckRadius.lgAll,
        side: BorderSide(color: DeckPalette.border),
      ),
      items: [
        PopupMenuItem<String>(
          value: 'delete',
          height: 34,
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 15, color: DeckPalette.danger),
              const SizedBox(width: 10),
              Text(
                context.s.deleteNotification,
                style: TextStyle(
                  fontSize: DeckType.body,
                  color: DeckPalette.danger,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    if (picked == 'delete') await _dismiss(ref, widget.entry.id);
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final note = entry.note;
    final hasTarget = cardLinkTarget(note.link) != null;
    final body = notificationBodyOf(note);
    final touch = isCompactWidth(context) || !isDesktopPlatform;

    final card = DeckSurface(
      radius: DeckRadius.md,
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      onTap: () => widget.onOpen(entry),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Icon(
              entry.read
                  ? Icons.notifications_none
                  : Icons.notifications_active,
              size: 16,
              color: entry.read ? DeckPalette.faint : DeckPalette.accent,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  notificationTitleOf(note),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.body,
                    height: DeckType.line,
                    fontWeight: entry.read ? FontWeight.w400 : FontWeight.w600,
                    color: entry.read ? DeckPalette.sub : DeckPalette.text,
                  ),
                ),
                if (body.isNotEmpty && body != note.app) ...[
                  const SizedBox(height: 3),
                  Text(
                    body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.caption,
                      color: DeckPalette.faint,
                    ),
                  ),
                ],
                const SizedBox(height: 5),
                Row(
                  children: [
                    Text(
                      note.app,
                      style: TextStyle(
                        fontSize: DeckType.micro,
                        color: DeckPalette.faint,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      formatRelative(note.datetime),
                      style: TextStyle(
                        fontSize: DeckType.micro,
                        color: DeckPalette.faint,
                      ),
                    ),
                    if (hasTarget) ...[
                      const Spacer(),
                      Icon(Icons.arrow_forward,
                          size: 13, color: DeckPalette.faint),
                    ],
                  ],
                ),
                if (note.hasActions)
                  _NotificationActions(
                    entry: entry,
                    onDone: () => ref
                        .read(notificationInboxProvider.notifier)
                        .markHandled(note.id),
                  ),
              ],
            ),
          ),
          // 桌面：鼠标落上去才出现垃圾桶。触屏没有 hover，走滑动删除。
          if (!touch)
            AnimatedOpacity(
              duration: const Duration(milliseconds: 120),
              opacity: _hover ? 1 : 0,
              child: IgnorePointer(
                ignoring: !_hover,
                child: Padding(
                  padding: const EdgeInsets.only(left: 4, top: 1),
                  child: IconBtn(
                    icon: Icons.delete_outline,
                    tooltip: context.s.deleteNotification,
                    color: DeckPalette.faint,
                    onTap: () => _dismiss(ref, note.id),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final row = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onSecondaryTapDown: touch
            ? null
            : (details) => _contextMenu(context, details.globalPosition),
        child: card,
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      // 滑动删除只留给触屏：桌面上鼠标划不动，还会跟横向滚动抢手势。
      child: touch
          ? Dismissible(
              key: ValueKey('notification-${note.id}'),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 16),
                decoration: BoxDecoration(
                  color: DeckPalette.danger.withValues(alpha: 0.14),
                  borderRadius: DeckRadius.mdAll,
                ),
                child: Icon(Icons.delete_outline,
                    size: 18, color: DeckPalette.danger),
              ),
              onDismissed: (_) => _dismiss(ref, note.id),
              child: row,
            )
          : row,
    );
  }
}
