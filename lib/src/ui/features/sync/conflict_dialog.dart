// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 面板上方的常驻条：有未能同步的改动或还在队列里的改动时提醒一句。
///
/// 两种状态分开说：失败的要用户拍板（可点开），排队的会自己重试（点不开）。
class UnsyncedBar extends StatelessWidget {
  const UnsyncedBar({
    super.key,
    required this.failed,
    required this.queued,
    required this.onOpen,
  });

  final int failed;
  final int queued;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final rejected = failed > 0;
    final color = rejected ? DeckPalette.warn : DeckPalette.sub;
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          Icon(
            rejected ? Icons.sync_problem : Icons.cloud_upload_outlined,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              rejected
                  ? context.s.unsyncedCount(failed)
                  : context.s.queuedCount(queued),
              style:
                  TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
            ),
          ),
          if (rejected) ...[
            Text(
              context.s.unsyncedRetry,
              style: TextStyle(
                  fontSize: DeckType.caption, color: DeckPalette.accent),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 16, color: DeckPalette.sub),
          ],
        ],
      ),
    );

    return Material(
      color: color.withValues(alpha: rejected ? 0.14 : 0.06),
      child: rejected
          ? InkWell(mouseCursor: DeckCursor.click, onTap: onOpen, child: body)
          : body,
    );
  }
}

/// 「N 条改动没能同步」的详情面板：逐条给出重试（用我的版本）
/// 或丢弃（用服务器版本）。
Future<void> showSyncConflicts(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (context) => const _ConflictsDialog(),
  );
}

class _ConflictsDialog extends ConsumerWidget {
  const _ConflictsDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conflicts = ref.watch(conflictsProvider);
    final actions = ref.read(deckActionsProvider);

    return Dialog(
      backgroundColor: DeckPalette.surface,
      shape: RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              DeckSpace.xl, DeckSpace.xl, DeckSpace.xl, DeckSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.s.unsyncedCount(conflicts.length),
                      style: TextStyle(
                        fontSize: DeckType.title,
                        fontWeight: FontWeight.w600,
                        color: DeckPalette.text,
                      ),
                    ),
                  ),
                  IconBtn(
                    icon: Icons.close,
                    tooltip: context.s.close,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                context.s.unsyncedHint,
                style: TextStyle(
                  fontSize: DeckType.caption,
                  height: 1.5,
                  color: DeckPalette.sub,
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: conflicts.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: EmptyHint(
                          icon: Icons.check_circle_outline,
                          title: context.s.unsyncedEmpty,
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: conflicts.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final conflict = conflicts[index];
                          return _ConflictRow(
                            conflict: conflict,
                            onRetry: () => actions.retryConflict(conflict),
                            onDiscard: () => actions.discardConflict(conflict),
                          );
                        },
                      ),
              ),
              if (conflicts.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () async {
                        await actions.discardAllConflicts();
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      child: Text(context.s.unsyncedDiscardAll),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConflictRow extends StatelessWidget {
  const _ConflictRow({
    required this.conflict,
    required this.onRetry,
    required this.onDiscard,
  });

  final FailedOp conflict;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: DeckRadius.smAll,
        border: Border.all(color: DeckPalette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            conflict.label,
            style: TextStyle(
              fontSize: DeckType.body,
              fontWeight: FontWeight.w600,
              color: DeckPalette.text,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            conflict.message,
            style: TextStyle(
              fontSize: DeckType.caption,
              height: 1.4,
              color: DeckPalette.sub,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: onDiscard,
                child: Text(
                  context.s.unsyncedDiscard,
                  style: TextStyle(color: DeckPalette.sub),
                ),
              ),
              const SizedBox(width: 4),
              TextButton(
                onPressed: onRetry,
                child: Text(
                  context.s.unsyncedRetry,
                  style: TextStyle(color: DeckPalette.accent),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
