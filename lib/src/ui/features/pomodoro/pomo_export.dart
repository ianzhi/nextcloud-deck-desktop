// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flutter_nc_deck/src/core/pomodoro_csv.dart';
import 'package:flutter_nc_deck/src/providers/pomodoro.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';

String _two(int v) => v.toString().padLeft(2, '0');

/// 导出当前账号的全部番茄记录为 CSV：桌面落「下载」目录并打开文件夹，
/// 其它平台落应用文档目录。返回文件路径；没有记录时返回 null。
Future<String?> exportPomodoroCsv(
  BuildContext context,
  WidgetRef ref,
) async {
  final s = context.s;
  final store = ref.read(pomodoroStoreProvider);
  final account = ref.read(activeAccountProvider)?.id ?? '';
  final sessions = await store.allSessions(account);
  if (sessions.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.pomoCsvEmpty)));
    }
    return null;
  }

  final csv = buildPomodoroCsv(sessions, s);
  final now = DateTime.now();
  final stamp =
      '${now.year}${_two(now.month)}${_two(now.day)}-${_two(now.hour)}${_two(now.minute)}';
  final fileName = 'pomodoro-$stamp.csv';

  Directory? dir;
  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    dir = await getDownloadsDirectory();
  }
  dir ??= await getApplicationDocumentsDirectory();
  final file = File('${dir.path}/$fileName');
  await file.writeAsString(csv);

  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${s.pomoCsvSaved}: ${file.path}')),
    );
  }
  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    final uri = Uri.file(dir.path);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }
  return file.path;
}
