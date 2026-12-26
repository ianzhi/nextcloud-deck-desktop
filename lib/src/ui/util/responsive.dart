// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/ui/design/tokens.dart';
import 'package:material_ui/material_ui.dart';

/// 断点：宽度小于它按手机/竖屏平板处理——底部标签栏、抽屉式看板列表、
/// 整页卡片详情、更宽的点按热区。
const double kCompactBreakpoint = 720;

/// 当前窗口是不是窄屏。判断依据只有宽度，转屏、分屏都会跟着变。
bool isCompactWidth(BuildContext context) =>
    MediaQuery.sizeOf(context).width < kCompactBreakpoint;

/// 触屏平台。
///
/// 用它决定两件和手感直接相关的事：拖动要用长按（否则一次竖向滑动就被
/// 当成拖卡片），滚动条不要常显（触屏没有「右边还有内容」的暗示需求）。
bool isTouchPlatform(BuildContext context) {
  final platform = Theme.of(context).platform;
  return platform == TargetPlatform.android ||
      platform == TargetPlatform.iOS ||
      platform == TargetPlatform.fuchsia;
}

/// 看板列的宽度。
///
/// 桌面上固定 268，一屏能并排几列就几列；手机上让它占屏宽的 86%，
/// 右边留出一点下一列的边——既有「可以横滑」的暗示，又能完整读一张卡。
double kanbanColumnWidth(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= kCompactBreakpoint) return DeckSize.boardColumn;
  return (width * 0.86).clamp(252.0, 320.0);
}
