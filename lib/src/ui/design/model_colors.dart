// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/models.dart';

/// 数据模型里的 `color` 是服务端原样给的十六进制串（`#RRGGBB` / `RRGGBB`），
/// 模型层只留字符串，转成 [Color] 是界面的事，放在这里。
///
/// 这样 `core/` 保持纯 Dart：写数据迁移、跑命令行脚本、写单测都不用拉起 Flutter。
extension DeckColorHex on String {
  /// `#RRGGBB` / `RRGGBB` / `#AARRGGBB` → [Color]。解析不了返回 null。
  Color? get deckColor {
    final hex = replaceAll('#', '');
    if (hex.isEmpty) return null;
    final value = int.tryParse(hex, radix: 16);
    if (value == null) return null;
    return Color(hex.length <= 6 ? 0xFF000000 | value : value);
  }

  /// 同上，但解析不了时给一个固定回退色（标签与看板标题要用）。
  Color deckColorOr(Color fallback) => deckColor ?? fallback;
}

/// 数据模型上的颜色入口，行为与拆分前完全一致。
extension DeckLabelColor on DeckLabel {
  Color get uiColor => color.deckColorOr(const Color(0xFF8E8E93));
}

extension DeckCardColor on DeckCard {
  /// 卡片左上角色条用的颜色；没有设置时返回 null。
  Color? get uiColor => color?.deckColor;
}

extension DeckBoardColor on DeckBoard {
  Color get uiColor => color.deckColorOr(const Color(0xFF4C8DFF));
}
