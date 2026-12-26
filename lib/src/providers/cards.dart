// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/state/card_filters.dart';

/// 看板筛选条件。
///
/// 语义按人的直觉定：**同一组内是「或」，跨组是「且」**。
/// - 勾了两个标签 = 「这些标签里任意一个的卡」（Trello 也是这么做的）；
///   想要「同时有这两个标签」不是用户的常见想法，做了反而要教。
/// - 指派给同样：我 / 未指派 / 其他人，任一命中即可。
/// - 到期、隐藏已完成、只看未读是开关式条件，与上面几组是「且」。
///
/// 筛选是**临时的视野**，不落盘、不按看板记忆：切走再回来就清空。
/// 记住筛选会让用户下次打开看板时以为卡片丢了。
final cardFiltersProvider =
    StateProvider<CardFilters>((ref) => const CardFilters());

/// 负责人 uid → 显示名。只在用户点开负责人选择时填一次，
/// 免得筛选条为了显示名字常驻一个成员请求。

/// 负责人 uid → 显示名。只在用户点开负责人选择时填一次，
/// 免得筛选条为了显示名字常驻一个成员请求。
final personNamesProvider =
    StateProvider<Map<String, String>>((ref) => const {});

/// 当前打开的看板。null 时回落到账号记忆的 lastBoardId。
