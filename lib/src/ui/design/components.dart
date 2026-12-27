// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/design/tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

export 'model_colors.dart';
export 'tokens.dart';

part 'components/pages.dart';
part 'components/surfaces.dart';
part 'components/controls.dart';
part 'components/dialogs.dart';

/// 基础组件层：卡片表面、输入框、按钮、分区、列表行。
///
/// 视图里不再直接写 `BoxDecoration(surface + border + radius)` 和
/// `InputDecoration(...)`——这类组合以前在 5 个文件里重复了 20 多次，
/// 想统一改一处边际就得全改。现在都收敛到这里。

/// 宽屏限宽容器：可用宽度超过上限时把内容夹到上限并居中。
///
/// 桌面上窗口可能 1400 宽，列表行被拉成一整条会非常难读（眼睛从左边扫到
/// 最右边才找到尾部的日期）。所以列表页和它的页头统一套这层限宽，超出的
/// 宽度变成左右留白；手机上宽度本来就不足上限，原样返回。
///
/// 上限来自设置里的「内容宽度」：定宽 = [defaultMax] 居中，全宽 = 不夹。
/// 这样列表页自己不用关心设置项存在与否，改设置后所有列表页一起重排。
///
/// 注意：这里用父级给的约束（也就是主区实际可用宽度），不要用
/// `MediaQuery.sizeOf`——那个是整窗宽度，含侧栏，会让居中的位置整体偏右。
