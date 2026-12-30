// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';

import 'pomodoro_store.dart';

String _two(int v) => v.toString().padLeft(2, '0');

/// 本地时间 `yyyy-MM-dd HH:mm:ss`。
String formatPomoDateTime(int? ms) {
  if (ms == null) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
  return '${d.year}-${_two(d.month)}-${_two(d.day)} '
      '${_two(d.hour)}:${_two(d.minute)}:${_two(d.second)}';
}

String _escape(String? value) {
  final v = value ?? '';
  if (v.contains(',') || v.contains('"') || v.contains('\n')) {
    return '"${v.replaceAll('"', '""')}"';
  }
  return v;
}

/// 把记录拼成 CSV 文本。
///
/// 类型 / 状态列保留稳定的英文枚举值（方便二次处理），表头跟随界面语言。
/// 开头加 UTF-8 BOM，否则 Excel 打开中文会乱码。
String buildPomodoroCsv(List<PomodoroSession> sessions, DeckStrings s) {
  final header = [
    s.pomoCsvColStart,
    s.pomoCsvColEnd,
    s.pomoCsvColKind,
    s.pomoCsvColPlanned,
    s.pomoCsvColActual,
    s.pomoCsvColStatus,
    s.pomoCsvColIndex,
    s.pomoCsvColBoard,
    s.pomoCsvColStack,
    s.pomoCsvColCard,
  ].map(_escape).join(',');

  final lines = <String>[header];
  for (final x in sessions) {
    lines.add([
      formatPomoDateTime(x.startedAt),
      formatPomoDateTime(x.endedAt),
      x.kind,
      x.plannedSeconds,
      x.actualSeconds,
      x.status,
      x.pomodoroIndex,
      x.card?.boardName,
      x.card?.stackName,
      x.card?.cardTitle,
    ].map((e) => _escape('$e')).join(','));
  }
  return '\uFEFF${lines.join('\r\n')}';
}
