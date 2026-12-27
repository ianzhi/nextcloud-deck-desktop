// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/design/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 应用内的未读提示：数字角标、纯红点，或者干脆不提示。
///
/// 样式统一从设置里取，所以侧栏、标题栏各处只要塞这个组件，
/// 用户改一次「通知 → 未读提示」就全跟着变。
class UnreadBadge extends ConsumerWidget {
  const UnreadBadge({
    super.key,
    required this.count,
    this.max = 99,
    this.color,
  });

  final int count;
  final int max;

  /// 底色，默认强调色；放在强调色底上时可以传别的颜色。
  final Color? color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(settingsProvider).valueOrNull?.badgeStyle ??
        DeckBadgeStyle.number;
    if (count <= 0 || style == DeckBadgeStyle.none) {
      return const SizedBox.shrink();
    }
    final tint = color ?? DeckPalette.accent;
    if (style == DeckBadgeStyle.dot) {
      return Semantics(
        label: '$count',
        child: Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
        ),
      );
    }
    return Semantics(
      label: '$count',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: tint,
          borderRadius: DeckRadius.xsAll,
        ),
        child: Text(
          count > max ? '$max+' : '$count',
          style: const TextStyle(
            fontSize: DeckType.micro,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
