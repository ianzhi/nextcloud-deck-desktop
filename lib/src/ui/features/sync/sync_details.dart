// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 打开统一同步详情：宽屏用对话框，窄屏（手机）进全屏页。
///
/// 待发送队列和被服务器拒绝的冲突都在这里。队列明细只在打开时查库，
/// 不放进全局 state，避免底部状态条跟着每一行队列频繁重建。
Future<void> showSyncDetails(BuildContext context) {
  if (isCompactWidth(context)) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const SyncDetailsPage()),
    );
  }
  return showDeckDialog<void>(
    context: context,
    builder: (_) => const SyncDetailsDialog(),
  );
}

/// 一条待发送操作 + 查好的人类可读描述。
class LabeledOp {
  const LabeledOp(this.op, this.label);
  final PendingOp op;
  final String label;
}

/// 一条冲突 + 查好的人类可读描述。
class LabeledConflict {
  const LabeledConflict(this.failed, this.label);
  final FailedOp failed;
  final String label;
}

/// 待发送队列（带名称反查）。同步状态变化或重放结束后重新读库。
final syncQueueProvider =
    FutureProvider.autoDispose<List<LabeledOp>>((ref) async {
  ref.watch(syncControllerProvider);
  final store = ref.watch(localStoreProvider);
  if (store == null) return const [];
  final ops = await store.readQueue();
  return [
    for (final op in ops) LabeledOp(op, await store.describeOp(op)),
  ];
});

/// 被服务器拒绝的冲突（带名称反查）。
final syncConflictsViewProvider =
    FutureProvider.autoDispose<List<LabeledConflict>>((ref) async {
  final failed = ref.watch(conflictsProvider);
  final store = ref.watch(localStoreProvider);
  return [
    for (final item in failed)
      LabeledConflict(
        item,
        store == null ? item.label : await store.describeOp(item.op),
      ),
  ];
});

class SyncDetailsDialog extends ConsumerWidget {
  const SyncDetailsDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DeckDialog(
      title: context.s.syncDetailsTitle,
      subtitle: context.s.syncDetailsSubtitle,
      icon: Icons.sync,
      iconTone: DeckDialogTone.accent,
      width: DeckDialogWidth.lg,
      maxHeightFactor: 0.85,
      onClose: () => Navigator.of(context).pop(),
      contentPadding: const EdgeInsets.all(DeckSpace.xxl),
      child: const SingleChildScrollView(child: SyncDetailsBody()),
    );
  }
}

/// 手机端全屏同步页。主操作放在底部固定按钮，符合拇指热区。
class SyncDetailsPage extends ConsumerWidget {
  const SyncDetailsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    final busy = sync.syncing || sync.flushing;
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      appBar: AppBar(title: Text(context.s.syncStatusTitle)),
      body: const SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(DeckSpace.xl),
          child: SyncDetailsBody(compact: true),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              DeckSpace.xl, DeckSpace.sm, DeckSpace.xl, DeckSpace.xl),
          child: DeckButton(
            label: context.s.syncNow,
            icon: Icons.sync,
            busy: busy,
            expand: true,
            onTap: busy
                ? null
                : () => ref.read(syncControllerProvider.notifier).syncNow(),
          ),
        ),
      ),
    );
  }
}

/// 桌面对话框和手机全屏页共用的内容。
class SyncDetailsBody extends ConsumerWidget {
  const SyncDetailsBody({super.key, this.compact = false});

  /// 手机全屏页：隐藏概览卡里的主按钮（底部已有固定大按钮）。
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final sync = ref.watch(syncControllerProvider);
    final conflictsAsync = ref.watch(syncConflictsViewProvider);
    final queueAsync = ref.watch(syncQueueProvider);
    final conflicts = conflictsAsync.valueOrNull ?? const [];
    final queue = queueAsync.valueOrNull ?? const [];

    final busy = sync.syncing || sync.flushing;
    final failedCount = conflicts.length;
    final queuedCount = sync.pending;

    final String headline;
    if (failedCount > 0 && queuedCount > 0) {
      headline = s.syncOverviewBoth(queuedCount, failedCount);
    } else if (failedCount > 0) {
      headline = s.syncOverviewFailed(failedCount);
    } else if (queuedCount > 0) {
      headline = s.syncOverviewPending(queuedCount);
    } else if (busy) {
      headline = s.syncing;
    } else {
      headline = s.syncOverviewDone;
    }

    final last = sync.lastSyncedAt;
    final meta = <String>[
      last == null ? s.syncNever : s.lastSync(formatRelative(last)),
      if (sync.banner(s) != null) sync.banner(s)!,
    ];

    final Color tone;
    final IconData icon;
    if (failedCount > 0) {
      tone = DeckPalette.danger;
      icon = Icons.error_outline;
    } else if (sync.serverDown) {
      tone = DeckPalette.warn;
      icon = Icons.dns_outlined;
    } else if (sync.offline) {
      tone = DeckPalette.sub;
      icon = Icons.cloud_off_outlined;
    } else if (queuedCount > 0) {
      tone = DeckPalette.warn;
      icon = Icons.cloud_upload_outlined;
    } else if (busy) {
      tone = DeckPalette.accent;
      icon = Icons.sync;
    } else {
      tone = DeckPalette.ok;
      icon = Icons.check_circle_outline;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _OverviewCard(
          tone: tone,
          icon: icon,
          spinning: busy,
          headline: headline,
          meta: meta.join(' · '),
          showAction: !compact,
          busy: busy,
          onSync: () => ref.read(syncControllerProvider.notifier).syncNow(),
        ),
        if (queue.isNotEmpty) ...[
          const SizedBox(height: DeckSpace.xxl),
          _SectionHeader(
            title: '${s.syncSectionQueued} · ${queue.length}',
            hint: s.syncQueuedHint,
          ),
          const SizedBox(height: DeckSpace.sm),
          for (final item in queue)
            Padding(
              padding: const EdgeInsets.only(bottom: DeckSpace.sm),
              child: _QueueRow(
                item: item,
                offline: sync.offline,
                flushing: sync.flushing,
                onRetry: () =>
                    ref.read(syncControllerProvider.notifier).flush(),
              ),
            ),
          const SizedBox(height: DeckSpace.xs),
          _NoteLine(text: s.syncQueueNoDiscard),
        ],
        if (conflicts.isNotEmpty) ...[
          const SizedBox(height: DeckSpace.xxl),
          _SectionHeader(
            title: '${s.syncSectionFailed} · ${conflicts.length}',
            tone: DeckPalette.danger,
            trailing: conflicts.length > 1
                ? DeckLinkButton(
                    label: s.unsyncedDiscardAll,
                    color: DeckPalette.sub,
                    onTap: () =>
                        ref.read(deckActionsProvider).discardAllConflicts(),
                  )
                : null,
          ),
          const SizedBox(height: DeckSpace.sm),
          for (final item in conflicts)
            Padding(
              padding: const EdgeInsets.only(bottom: DeckSpace.sm),
              child: _ConflictRow(
                item: item,
                onRetry: () =>
                    ref.read(deckActionsProvider).retryConflict(item.failed),
                onDiscard: () =>
                    ref.read(deckActionsProvider).discardConflict(item.failed),
              ),
            ),
        ],
        if (queue.isEmpty && conflicts.isEmpty && !busy)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: DeckSpace.xxl),
            child: EmptyHint(
              icon: Icons.check_circle_outline,
              title: s.syncOverviewDone,
            ),
          ),
      ],
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({
    required this.tone,
    required this.icon,
    required this.spinning,
    required this.headline,
    required this.meta,
    required this.showAction,
    required this.busy,
    required this.onSync,
  });

  final Color tone;
  final IconData icon;
  final bool spinning;
  final String headline;
  final String meta;
  final bool showAction;
  final bool busy;
  final VoidCallback onSync;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Container(
      padding: const EdgeInsets.all(DeckSpace.xl),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: DeckRadius.mdAll,
        border: Border.all(color: DeckPalette.border),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tone.withValues(alpha: 0.12),
              borderRadius: DeckRadius.smAll,
            ),
            alignment: Alignment.center,
            child: spinning
                ? SizedBox(
                    width: 17,
                    height: 17,
                    child:
                        CircularProgressIndicator(strokeWidth: 2, color: tone),
                  )
                : Icon(icon, size: 19, color: tone),
          ),
          const SizedBox(width: DeckSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  headline,
                  style: TextStyle(
                    fontSize: DeckType.label,
                    fontWeight: FontWeight.w600,
                    color: DeckPalette.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    height: 1.4,
                    color: DeckPalette.sub,
                  ),
                ),
              ],
            ),
          ),
          if (showAction) ...[
            const SizedBox(width: DeckSpace.md),
            DeckButton(
              label: s.syncNow,
              icon: Icons.sync,
              busy: busy,
              dense: true,
              onTap: busy ? null : onSync,
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.hint,
    this.tone,
    this.trailing,
  });

  final String title;
  final String? hint;
  final Color? tone;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: DeckType.label,
                  fontWeight: FontWeight.w600,
                  color: tone ?? DeckPalette.text,
                ),
              ),
              if (hint != null) ...[
                const SizedBox(height: 2),
                Text(
                  hint!,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: DeckPalette.faint,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    required this.item,
    required this.offline,
    required this.flushing,
    required this.onRetry,
  });

  final LabeledOp item;
  final bool offline;
  final bool flushing;
  final VoidCallback onRetry;

  IconData get _icon {
    final path = item.op.path;
    if (path.endsWith('/comments')) return Icons.chat_bubble_outline;
    if (path.contains('/reorder') || path.contains('/move')) {
      return Icons.drive_file_move_outline;
    }
    if (item.op.method == 'DELETE') return Icons.delete_outline;
    if (item.op.method == 'POST') return Icons.add;
    return Icons.edit_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final op = item.op;
    final status = offline
        ? s.syncWaitingNetwork
        : flushing
            ? s.syncing
            : s.syncQueuedWaiting;
    final meta = <String>[
      status,
      if (op.attempts > 0) s.syncAttempts(op.attempts),
      s.syncEnqueuedAgo(formatRelative(op.createdAt)),
    ].join(' · ');

    return Container(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.lg, DeckSpace.md, DeckSpace.sm, DeckSpace.md),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: DeckRadius.smAll,
        border: Border.all(color: DeckPalette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(_icon, size: 16, color: DeckPalette.sub),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.label,
                  style: TextStyle(
                    fontSize: DeckType.body,
                    fontWeight: FontWeight.w500,
                    color: DeckPalette.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: DeckPalette.faint,
                  ),
                ),
              ],
            ),
          ),
          // 断网时手动重试只会立刻再失败并累加次数，交给网络恢复后的自动退避。
          if (!offline)
            DeckLinkButton(
              label: s.syncRetryNow,
              onTap: flushing ? null : onRetry,
            ),
        ],
      ),
    );
  }
}

class _ConflictRow extends StatelessWidget {
  const _ConflictRow({
    required this.item,
    required this.onRetry,
    required this.onDiscard,
  });

  final LabeledConflict item;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final failed = item.failed;
    return Container(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.lg, DeckSpace.md, DeckSpace.sm, DeckSpace.sm),
      decoration: BoxDecoration(
        color: DeckPalette.danger.withValues(alpha: 0.06),
        borderRadius: DeckRadius.smAll,
        border: Border.all(color: DeckPalette.danger.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.label,
            style: TextStyle(
              fontSize: DeckType.body,
              fontWeight: FontWeight.w600,
              color: DeckPalette.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            failed.message,
            style: TextStyle(
              fontSize: DeckType.caption,
              height: 1.4,
              color: DeckPalette.sub,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            formatRelative(failed.failedAt),
            style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              DeckLinkButton(
                label: s.unsyncedDiscard,
                onTap: onDiscard,
                color: DeckPalette.sub,
              ),
              const SizedBox(width: DeckSpace.xs),
              DeckLinkButton(
                label: s.unsyncedRetry,
                onTap: onRetry,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NoteLine extends StatelessWidget {
  const _NoteLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.info_outline, size: 13, color: DeckPalette.faint),
        ),
        const SizedBox(width: DeckSpace.xs),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: DeckType.caption,
              height: 1.5,
              color: DeckPalette.faint,
            ),
          ),
        ),
      ],
    );
  }
}
