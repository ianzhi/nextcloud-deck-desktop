// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/state/account_actions.dart';
import 'package:flutter_nc_deck/src/state/calendar_sync.dart';

/// 账号层面的操作：添加、切换、删除、补显示名。
final accountActionsProvider =
    Provider<AccountActions>((ref) => AccountActions(ref));

/// 卡片到期日 → 系统日历的单向同步。开关在设置里。
final calendarSyncProvider =
    Provider<CalendarSync>((ref) => CalendarSync(ref));
