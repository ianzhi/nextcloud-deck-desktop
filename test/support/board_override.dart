// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';

/// 把「当前看板」固定成给定内容，绕开网络与磁盘。
///
/// 界面读的还是 [boardProvider]（合并视图），所以覆盖数据源
/// [boardRemoteProvider] 就够了；缓存那一路在测试里本来就是空的。
Override boardOverride(DeckBoard? board) =>
    boardRemoteProvider.overrideWith(() => FixedBoardNotifier(board));

/// 固定值的看板状态：applyLocal 照常生效，界面上的乐观更新仍然可测。
class FixedBoardNotifier extends BoardNotifier {
  FixedBoardNotifier(this.fixed);

  final DeckBoard? fixed;

  @override
  Future<DeckBoard?> build() async => fixed;
}
