// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'command_palette.dart';

export 'command_palette.dart' show showCommandPalette;

/// 历史入口名（⌘F、侧栏搜索框、标题搜索图标、托盘搜索令牌都调它）。
///
/// 命令面板上线后这里只负责打开面板并在选中后执行跳转；面板本身的实现、
/// 全文检索与最近记录都在 `command_palette.dart`。
Future<void> showCardSearch(BuildContext context, WidgetRef ref) async {
  final selection = await showCommandPalette(context, ref);
  if (selection == null || !context.mounted) return;
  await handlePaletteSelection(context, ref, selection);
}
