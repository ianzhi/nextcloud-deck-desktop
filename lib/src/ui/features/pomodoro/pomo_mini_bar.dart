// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/pomodoro.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_controller.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_settings.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'pomodoro_page.dart';

/// 手机端底部导航上方的悬浮计时条。
///
/// 只有存在「已开始且未结束」的番茄/休息段时才出现；点主体进入完整番茄页，
/// 右侧给最常用的暂停 / 跳过 / 结束，不用进页面也能控制。
class PomoMiniBar extends ConsumerWidget {
  const PomoMiniBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      pomodoroSettingsProvider.select((s) => s.enabled),
    );
    if (!enabled) return const SizedBox.shrink();
    final state = ref.watch(pomodoroControllerProvider);
    // 空闲（没开始过、也不在跑）时不占位。
    if (state.periodStartedAt == null && !state.running) {
      return const SizedBox.shrink();
    }

    final s = context.s;
    final controller = ref.read(pomodoroControllerProvider.notifier);
    final mm = (state.remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (state.remainingSeconds % 60).toString().padLeft(2, '0');
    final phaseLabel = switch (state.phase) {
      PomoPhase.focus => s.pomoPhaseFocus,
      PomoPhase.shortBreak => s.pomoPhaseShort,
      PomoPhase.longBreak => s.pomoPhaseLong,
    };
    final title = state.card?.cardTitle ?? phaseLabel;
    final accent =
        state.isBreak ? DeckPalette.ok : DeckPalette.accent;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
      child: Material(
        color: DeckPalette.text,
        elevation: 6,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PomodoroPage()),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 9, 8, 9),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$mm:$ss',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    fontFeatures: [],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.78),
                    ),
                  ),
                ),
                _MiniIcon(
                  icon: state.running
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  onTap: controller.toggle,
                ),
                _MiniIcon(
                  icon: Icons.skip_next_rounded,
                  onTap: controller.skip,
                ),
                _MiniIcon(
                  icon: Icons.close_rounded,
                  onTap: controller.reset,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniIcon extends StatelessWidget {
  const _MiniIcon({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(icon, size: 18, color: Colors.white),
      ),
    );
  }
}
