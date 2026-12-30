// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/pomodoro.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_controller.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_settings.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'pomo_card_picker.dart';
import 'pomo_settings_view.dart';
import 'pomo_stats_view.dart';

enum _PomoSub { timer, stats, settings }

/// 番茄钟面板。桌面是右栏的一个面板，手机从「我的」push 进来；
/// 统计 / 设置作为页内子视图切换，不额外占底部标签。
class PomodoroPage extends ConsumerStatefulWidget {
  const PomodoroPage({super.key, this.openSettings = false});

  /// 从「设置 → 番茄钟」进入时直接落到设置子页。
  final bool openSettings;

  @override
  ConsumerState<PomodoroPage> createState() => _PomodoroPageState();
}

class _PomodoroPageState extends ConsumerState<PomodoroPage> {
  late _PomoSub _sub =
      widget.openSettings ? _PomoSub.settings : _PomoSub.timer;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final enabled = ref.watch(
      pomodoroSettingsProvider.select((x) => x.enabled),
    );
    // 功能被关闭后，这个页面只保留设置（用户从系统设置进来重新打开），
    // 不再显示计时主页。
    final effectiveSub = enabled ? _sub : _PomoSub.settings;
    final canPop = Navigator.of(context).canPop();
    return ColoredBox(
      color: DeckPalette.bg,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 10, 2),
              child: Row(
                children: [
                  if (_shouldShowBack(enabled, canPop))
                    IconButton(
                      icon: const Icon(Icons.arrow_back, size: 20),
                      color: DeckPalette.text,
                      onPressed: () => _handleBack(enabled, canPop),
                    )
                  else
                    const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.pomoTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: DeckPalette.text,
                      ),
                    ),
                  ),
                  if (enabled) ...[
                    _TopIcon(
                      icon: Icons.bar_chart_rounded,
                      selected: effectiveSub == _PomoSub.stats,
                      onTap: () => setState(() => _sub =
                          _sub == _PomoSub.stats
                              ? _PomoSub.timer
                              : _PomoSub.stats),
                    ),
                    _TopIcon(
                      icon: Icons.settings_outlined,
                      selected: effectiveSub == _PomoSub.settings,
                      onTap: () => setState(() => _sub =
                          _sub == _PomoSub.settings
                              ? _PomoSub.timer
                              : _PomoSub.settings),
                    ),
                  ] else
                    const SizedBox(width: 96),
                ],
              ),
            ),
            Expanded(
              child: switch (effectiveSub) {
                _PomoSub.timer => const _TimerView(),
                _PomoSub.stats => const PomoStatsView(),
                _PomoSub.settings => const PomoSettingsView(),
              },
            ),
          ],
        ),
      ),
    );
  }

  bool _shouldShowBack(bool enabled, bool canPop) {
    if (!enabled) return canPop;
    if (_sub != _PomoSub.timer) return true;
    return canPop;
  }

  void _handleBack(bool enabled, bool canPop) {
    if (!enabled) {
      if (canPop) Navigator.of(context).pop();
      return;
    }
    // 从系统设置直达的设置页：手机上返回直接退出，不落到计时主页。
    if (widget.openSettings && _sub == _PomoSub.settings && canPop) {
      Navigator.of(context).pop();
      return;
    }
    if (_sub != _PomoSub.timer) {
      setState(() => _sub = _PomoSub.timer);
      return;
    }
    if (canPop) Navigator.of(context).pop();
  }
}

class _TopIcon extends StatelessWidget {
  const _TopIcon({
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 19),
      color: selected ? DeckPalette.accent : DeckPalette.sub,
      onPressed: onTap,
    );
  }
}

class _TimerView extends ConsumerWidget {
  const _TimerView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final state = ref.watch(pomodoroControllerProvider);
    final controller = ref.read(pomodoroControllerProvider.notifier);
    final today = ref.watch(pomodoroTodayProvider).valueOrNull;
    final settings = ref.watch(pomodoroSettingsProvider);

    final mm = (state.remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (state.remainingSeconds % 60).toString().padLeft(2, '0');

    final hint = !state.booted
        ? ''
        : state.phase == PomoPhase.focus
            ? (state.running
                ? s.pomoHintFocusRunning
                : (state.periodStartedAt == null
                    ? s.pomoHintReady
                    : s.pomoHintFocusPaused))
            : (state.running
                ? s.pomoHintBreakRunning
                : s.pomoHintBreakPaused);

    final idle = state.periodStartedAt == null && !state.running;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            _LinkedCardBar(),
            const SizedBox(height: 22),
            Center(
              child: _PhaseSwitch(
                phase: state.phase,
                onChanged: controller.selectPhase,
              ),
            ),
            const SizedBox(height: 26),
            SizedBox(
              width: 250,
              height: 250,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: 1 - state.progress,
                      strokeWidth: 13,
                      backgroundColor: DeckPalette.surfaceHi,
                      valueColor: AlwaysStoppedAnimation(
                        state.isBreak
                            ? DeckPalette.ok
                            : DeckPalette.accent,
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$mm:$ss',
                        style: TextStyle(
                          fontSize: 56,
                          fontWeight: FontWeight.w300,
                          height: 1.05,
                          color: DeckPalette.text,
                          fontFeatures: const [],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        hint,
                        style: TextStyle(
                            fontSize: 12.5, color: DeckPalette.sub),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.pomoCompletedPercent(
                            (state.progress * 100).round()),
                        style: TextStyle(
                            fontSize: 11, color: DeckPalette.faint),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            _CycleDots(
              total: settings.longEvery,
              completed: state.cycleCompleted,
              inFocus: state.phase == PomoPhase.focus,
            ),
            const SizedBox(height: 6),
            Center(
              child: Text(
                s.pomoCycleProgress(
                  state.focusIndex
                      .clamp(1, settings.longEvery)
                      .toInt(),
                  settings.longEvery,
                ),
                style: TextStyle(fontSize: 12, color: DeckPalette.faint),
              ),
            ),
            const SizedBox(height: 24),
            _TodayBar(
              count: today?.focusCount ?? 0,
              seconds: today?.focusSeconds ?? 0,
              tasks: today?.tasks.length ?? 0,
            ),
            const SizedBox(height: 26),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _CircleButton(
                  size: 52,
                  enabled: !idle,
                  icon: Icons.refresh,
                  onTap: controller.reset,
                ),
                const SizedBox(width: 28),
                _MainControl(
                  running: state.running,
                  onTap: controller.toggle,
                ),
                const SizedBox(width: 28),
                _CircleButton(
                  size: 52,
                  enabled: !idle,
                  icon: Icons.skip_next_rounded,
                  onTap: controller.skip,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LinkedCardBar extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final card = ref.watch(
      pomodoroControllerProvider.select((st) => st.card),
    );

    if (card == null) {
      return Align(
        alignment: Alignment.center,
        child: TextButton.icon(
          onPressed: () => showPomoCardPicker(context),
          icon: Icon(Icons.link, size: 17, color: DeckPalette.accent),
          label: Text(
            s.pomoPickCard,
            style: TextStyle(fontSize: 13, color: DeckPalette.accent),
          ),
          style: TextButton.styleFrom(
            backgroundColor: DeckPalette.surface,
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: DeckPalette.accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => showPomoCardPicker(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.cardTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: DeckPalette.text),
                  ),
                  if ((card.boardName ?? '').isNotEmpty)
                    Text(
                      s.pomoCardSubtitle(
                          card.boardName ?? '', card.stackName ?? ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11, color: DeckPalette.faint),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            color: DeckPalette.faint,
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                ref.read(pomodoroControllerProvider.notifier).setCard(null),
          ),
        ],
      ),
    );
  }
}

class _PhaseSwitch extends StatelessWidget {
  const _PhaseSwitch({required this.phase, required this.onChanged});

  final PomoPhase phase;
  final ValueChanged<PomoPhase> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final labels = {
      PomoPhase.focus: s.pomoPhaseFocus,
      PomoPhase.shortBreak: s.pomoPhaseShort,
      PomoPhase.longBreak: s.pomoPhaseLong,
    };
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final p in PomoPhase.values)
            GestureDetector(
              onTap: () => onChanged(p),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                decoration: BoxDecoration(
                  color: p == phase
                      ? DeckPalette.surface
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  labels[p]!,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        p == phase ? FontWeight.w600 : FontWeight.w400,
                    color: p == phase ? DeckPalette.text : DeckPalette.faint,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CycleDots extends StatelessWidget {
  const _CycleDots({
    required this.total,
    required this.completed,
    required this.inFocus,
  });

  final int total;
  final int completed;
  final bool inFocus;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < total; i++)
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < completed ? DeckPalette.accent : Colors.transparent,
              border: Border.all(
                color: i == completed && inFocus
                    ? DeckPalette.accent
                    : DeckPalette.faint,
                width: 1.6,
              ),
            ),
          ),
      ],
    );
  }
}

class _TodayBar extends StatelessWidget {
  const _TodayBar({
    required this.count,
    required this.seconds,
    required this.tasks,
  });

  final int count;
  final int seconds;
  final int tasks;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final minutes = seconds ~/ 60;
    final duration = minutes >= 60
        ? '${minutes ~/ 60}h${minutes % 60}m'
        : '${minutes}m';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _Cell(value: '$count', label: s.pomoTodayCount),
          _divider(),
          _Cell(value: duration, label: s.pomoTodayFocus),
          _divider(),
          _Cell(value: '$tasks', label: s.pomoTodayTasks),
        ],
      ),
    );
  }

  Widget _divider() =>
      Container(width: 1, height: 30, color: DeckPalette.divider);
}

class _Cell extends StatelessWidget {
  const _Cell({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: DeckPalette.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(fontSize: 11.5, color: DeckPalette.faint)),
        ],
      ),
    );
  }
}

class _MainControl extends StatelessWidget {
  const _MainControl({required this.running, required this.onTap});

  final bool running;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DeckPalette.surfaceHi,
      shape: CircleBorder(
        side: BorderSide(color: DeckPalette.border, width: 1),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 78,
          height: 78,
          child: Icon(
            running ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: 38,
            color: DeckPalette.text,
          ),
        ),
      ),
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.size,
    required this.icon,
    required this.onTap,
    this.enabled = true,
  });

  final double size;
  final IconData icon;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? DeckPalette.sub : DeckPalette.faint;
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: DeckPalette.surface,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, size: 22, color: color),
          ),
        ),
      ),
    );
  }
}
