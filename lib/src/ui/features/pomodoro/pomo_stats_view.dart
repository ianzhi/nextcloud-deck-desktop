// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/pomodoro_stats.dart';
import 'package:flutter_nc_deck/src/providers/pomodoro.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'pomo_export.dart';

String formatPomoDuration(int seconds) {
  final m = seconds ~/ 60;
  if (m < 60) return '${m}m';
  final h = m ~/ 60;
  final rm = m % 60;
  return rm == 0 ? '${h}h' : '${h}h${rm}m';
}

class PomoStatsView extends ConsumerStatefulWidget {
  const PomoStatsView({super.key});

  @override
  ConsumerState<PomoStatsView> createState() => _PomoStatsViewState();
}

class _PomoStatsViewState extends ConsumerState<PomoStatsView> {
  PomoRange _range = PomoRange.week;
  bool _exporting = false;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final async = ref.watch(pomodoroRangeStatsProvider(_range));

    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Text('$e', style: TextStyle(color: DeckPalette.faint)),
      ),
      data: (stats) {
        final bars = _visibleDaily(stats.daily);
        final maxSeconds = bars.fold<int>(
          0,
          (m, e) => e.value > m ? e.value : m,
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Row(
              children: [
                Text(
                  s.pomoStats,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: DeckPalette.text,
                  ),
                ),
                const Spacer(),
                _RangeSwitch(
                  range: _range,
                  onChanged: (r) => setState(() => _range = r),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _StatCard(
                    label: s.pomoStatCount, value: '${stats.focusCount}'),
                const SizedBox(width: 8),
                _StatCard(
                    label: s.pomoStatDuration,
                    value: formatPomoDuration(stats.focusSeconds)),
                const SizedBox(width: 8),
                _StatCard(
                    label: s.pomoStatDailyAvg,
                    value: '${stats.averageMinutes}'),
                const SizedBox(width: 8),
                _StatCard(
                    label: s.pomoStatStreak, value: '${stats.streakDays}'),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
              decoration: BoxDecoration(
                color: DeckPalette.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: 132,
                    child: bars.isEmpty || maxSeconds == 0
                        ? Center(
                            child: Text(
                              s.pomoNoStats,
                              style: TextStyle(
                                  color: DeckPalette.faint, fontSize: 12.5),
                            ),
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (var i = 0; i < bars.length; i++)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 2),
                                    child: FractionallySizedBox(
                                      heightFactor:
                                          (bars[i].value / maxSeconds)
                                              .clamp(0.03, 1.0),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: DeckPalette.accent
                                              .withValues(
                                                  alpha: bars[i].value > 0
                                                      ? 0.9
                                                      : 0.18),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                  ),
                  if (bars.isNotEmpty && _range == PomoRange.week)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          for (final d in bars)
                            Expanded(
                              child: Center(
                                child: Text(
                                  _weekday(d.key.weekday),
                                  style: TextStyle(
                                      fontSize: 10,
                                      color: DeckPalette.faint),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(
              s.pomoTaskRanking,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: DeckPalette.sub,
              ),
            ),
            const SizedBox(height: 8),
            if (stats.tasks.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: DeckPalette.surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  s.pomoNoStats,
                  style: TextStyle(color: DeckPalette.faint, fontSize: 12.5),
                ),
              )
            else
              ...stats.tasks.take(8).map((t) {
                final maxTask = stats.tasks.first.focusSeconds;
                final fraction =
                    maxTask == 0 ? 0.0 : t.focusSeconds / maxTask;
                final title =
                    t.title.isEmpty ? s.pomoUnlinkedTask : t.title;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: DeckPalette.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 13, color: DeckPalette.text),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${t.count} · ${formatPomoDuration(t.focusSeconds)}',
                            style: TextStyle(
                                fontSize: 11.5, color: DeckPalette.faint),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: fraction,
                          minHeight: 5,
                          backgroundColor: DeckPalette.surfaceHi,
                          valueColor: AlwaysStoppedAnimation(
                              DeckPalette.accent.withValues(alpha: 0.85)),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: _exporting ? null : () => _exportCsv(context),
              icon: _exporting
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_outlined, size: 18),
              label: Text(s.pomoCsvExport),
              style: OutlinedButton.styleFrom(
                foregroundColor: DeckPalette.text,
                side: BorderSide(color: DeckPalette.border),
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 「全部」范围可能横跨很久，柱状只取最近 30 个有记录的日期，避免上千根。
  List<MapEntry<DateTime, int>> _visibleDaily(
      List<MapEntry<DateTime, int>> daily) {
    if (_range != PomoRange.all) return daily;
    if (daily.length <= 30) return daily;
    return daily.sublist(daily.length - 30);
  }

  String _weekday(int w) =>
      const ['一', '二', '三', '四', '五', '六', '日'][w - 1];

  Future<void> _exportCsv(BuildContext context) async {
    setState(() => _exporting = true);
    try {
      await exportPomodoroCsv(context, ref);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

class _RangeSwitch extends StatelessWidget {
  const _RangeSwitch({required this.range, required this.onChanged});

  final PomoRange range;
  final ValueChanged<PomoRange> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final labels = {
      PomoRange.week: s.pomoRangeWeek,
      PomoRange.month: s.pomoRangeMonth,
      PomoRange.all: s.pomoRangeAll,
    };
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final r in PomoRange.values)
            GestureDetector(
              onTap: () => onChanged(r),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: r == range ? DeckPalette.surface : Colors.transparent,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  labels[r]!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        r == range ? FontWeight.w600 : FontWeight.w400,
                    color: r == range ? DeckPalette.text : DeckPalette.faint,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: DeckPalette.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: DeckPalette.text,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: DeckPalette.faint),
            ),
          ],
        ),
      ),
    );
  }
}
