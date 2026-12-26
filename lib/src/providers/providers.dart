// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

// 应用层的 Riverpod 提供者：这里只有声明与装配，业务类各在 lib/src/state/。
//
// 按域分文件（core / board / cards / my_day / notifications / sync / account /
// actions / ui），这里只是统一出口，界面与控制器都从这里取提供者。
export 'package:flutter_nc_deck/src/providers/core.dart';
export 'package:flutter_nc_deck/src/providers/account.dart';
export 'package:flutter_nc_deck/src/providers/board.dart';
export 'package:flutter_nc_deck/src/providers/cards.dart';
export 'package:flutter_nc_deck/src/providers/my_day.dart';
export 'package:flutter_nc_deck/src/providers/notifications.dart';
export 'package:flutter_nc_deck/src/providers/feedback.dart';
export 'package:flutter_nc_deck/src/providers/logs.dart';
export 'package:flutter_nc_deck/src/providers/sync.dart';
export 'package:flutter_nc_deck/src/providers/actions.dart';
export 'package:flutter_nc_deck/src/providers/ui.dart';
