// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/conflicts.dart';
import 'package:flutter_nc_deck/src/state/sync_controller.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/sync/sync_details.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面底部常驻同步状态条（28px）。
///
/// 多条异常并存时只显示优先级最高的一条，其余和完整队列都在点开的
/// [SyncDetailsDialog] 里。凭证失效（401）时这里让位给外壳顶部不可关闭的
/// 登录失效横幅，避免一屏两条红条重复提示。
class SyncStatusBar extends ConsumerWidget {
  const SyncStatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 401 由顶部 SignedOutBanner 统一承接（带「去设置重新登录」），底条不重复。
    if (ref.watch(credentialsInvalidProvider)) {
      return const SizedBox.shrink();
    }

    final s = context.s;
    final sync = ref.watch(syncControllerProvider);
    final failed = ref.watch(conflictsProvider).length;
    final indicator = _indicatorOf(sync, failed);
    final busy = sync.syncing || sync.flushing;

    final String headline;
    if (failed > 0) {
      headline = s.unsyncedCount(failed);
    } else if (sync.serverDown || sync.offline) {
      headline = sync.banner(s) ?? s.syncing;
    } else if (sync.pending > 0) {
      headline = busy ? s.syncing : s.pendingSync(sync.pending);
    } else if (busy) {
      headline = s.syncing;
    } else {
      final last = sync.lastSyncedAt;
      headline = last == null ? s.syncNever : s.lastSync(formatRelative(last));
    }

    final attention = failed > 0 ||
        sync.serverDown ||
        sync.offline ||
        sync.pending > 0 ||
        busy;
    final last = sync.lastSyncedAt;

    return Material(
      color: attention
          ? indicator.color.withValues(alpha: 0.08)
          : DeckPalette.surface,
      child: InkWell(
        onTap: () => showSyncDetails(context),
        child: Container(
          height: 28,
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: DeckPalette.divider, width: 0.5),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: DeckSpace.lg),
          child: Row(
            children: [
              if (indicator.spinning)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                      strokeWidth: 1.6, color: indicator.color),
                )
              else
                Icon(indicator.icon, size: 14, color: indicator.color),
              const SizedBox(width: DeckSpace.sm),
              Flexible(
                child: Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    fontWeight: FontWeight.w600,
                    color: attention ? indicator.color : DeckPalette.sub,
                  ),
                ),
              ),
              if (attention && last != null) ...[
                const SizedBox(width: DeckSpace.md),
                Text(
                  formatRelative(last),
                  maxLines: 1,
                  style: TextStyle(
                      fontSize: DeckType.caption, color: DeckPalette.faint),
                ),
              ],
              const Spacer(),
              if (busy)
                const SizedBox(width: DeckSpace.xs)
              else if (failed > 0)
                DeckLinkButton(
                  label: s.syncDetailsTitle,
                  color: DeckPalette.danger,
                  onTap: () => showSyncDetails(context),
                )
              else if (sync.offline || sync.serverDown || sync.pending > 0)
                DeckLinkButton(
                  label: s.syncNow,
                  color: DeckPalette.sub,
                  onTap: () =>
                      ref.read(syncControllerProvider.notifier).syncNow(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 手机看板标题栏的同步状态图标：44×44 触控区，异常变色 + 待处理角标。
///
/// 点击进全屏 [SyncDetailsPage]。401 时同样让位给顶部登录失效横幅。
class SyncStatusIcon extends ConsumerWidget {
  const SyncStatusIcon({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(credentialsInvalidProvider)) {
      return const SizedBox.shrink();
    }

    final sync = ref.watch(syncControllerProvider);
    final failed = ref.watch(conflictsProvider).length;
    final indicator = _indicatorOf(sync, failed);
    final badge = failed + sync.pending;

    return IconButton(
      tooltip: context.s.syncDetailsTitle,
      onPressed: () => showSyncDetails(context),
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
      padding: EdgeInsets.zero,
      icon: SizedBox(
        width: 24,
        height: 24,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            if (indicator.spinning)
              SizedBox(
                width: 19,
                height: 19,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: indicator.color),
              )
            else
              Icon(indicator.icon, size: 20, color: indicator.color),
            if (badge > 0)
              Positioned(
                right: -5,
                top: -4,
                child: Container(
                  constraints:
                      const BoxConstraints(minWidth: 14, minHeight: 14),
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: failed > 0 ? DeckPalette.danger : DeckPalette.accent,
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: DeckPalette.surface, width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    badge > 99 ? '99+' : '$badge',
                    style: const TextStyle(
                      fontSize: 8.5,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Indicator {
  const _Indicator({
    required this.color,
    required this.icon,
    this.spinning = false,
  });

  final Color color;
  final IconData icon;
  final bool spinning;
}

/// 统一的状态优先级：冲突 > 服务器故障 > 离线 > 待发送/同步中 > 已同步。
_Indicator _indicatorOf(SyncState sync, int failed) {
  if (failed > 0) {
    return _Indicator(color: DeckPalette.danger, icon: Icons.error_outline);
  }
  if (sync.serverDown) {
    return _Indicator(color: DeckPalette.warn, icon: Icons.dns_outlined);
  }
  if (sync.offline) {
    return _Indicator(color: DeckPalette.sub, icon: Icons.cloud_off_outlined);
  }
  if (sync.pending > 0 || sync.flushing || sync.syncing) {
    return _Indicator(
      color: DeckPalette.accent,
      icon: Icons.sync,
      spinning: sync.flushing || sync.syncing,
    );
  }
  return _Indicator(color: DeckPalette.ok, icon: Icons.cloud_done_outlined);
}
