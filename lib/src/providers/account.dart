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

/// 写操作：**本地优先**。
///
/// 卡片和列的增删改都先把结果写进本地副本并立刻刷新界面（断网也照常可用），
/// 同时把等价的一次 REST 请求排进「待同步」队列，然后马上尝试推给服务器：
///
/// - 在线：推送成功后重新拉服务器数据，临时 id 换成真实 id；
/// - 断网：本地改动保留，队列留着，网络回来（重试定时器 / 手动刷新）时补发；
/// - 服务器明确拒绝（冲突、已被删）：丢掉这条操作，回落到服务器版本并提示。
///
/// 看板级的建/改名/删除需要联网才有意义（服务器要分配 id），断网时直接提示。
