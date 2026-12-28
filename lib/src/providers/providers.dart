// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

// 应用层的 Riverpod 提供者：这里只有声明与装配，业务类各在 lib/src/state/。
//
// 按域分文件（core / board / cards / my_day / notifications / sync / account /
// actions / ui），这里只是统一出口，界面与控制器都从这里取提供者。
// DeckClient 的接口按域拆在 core/api/*.dart、以 extension 挂在同一个类上，
// 所以取到 client 的地方要能看见这个库（否则 extension 方法不可见）。
export 'package:flutter_nc_deck/src/core/deck_client.dart';
export 'package:flutter_nc_deck/src/providers/auth.dart';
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
export 'package:flutter_nc_deck/src/providers/lock.dart';
export 'package:flutter_nc_deck/src/providers/profile.dart';
export 'package:flutter_nc_deck/src/providers/ui.dart';
