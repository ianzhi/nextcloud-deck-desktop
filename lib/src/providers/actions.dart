// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/state/deck_actions.dart';

/// 写操作：**本地优先**。
///
/// 卡片和列的增删改都先把结果写进本地副本并立刻刷新界面（断网也照常可用），
/// 同时把等价的一次 REST 请求排进「待同步」队列，然后马上尝试推给服务器：
///
/// - 在线：推送成功后把新建对象的临时 id **就地**换成服务端真 id，
///   不重拉整板（整板重拉要付 GET + 重建界面，而答案只是一个 id）；
/// - 断网：本地改动保留，队列留着，网络回来（重试定时器 / 手动刷新）时补发；
/// - 服务器明确拒绝（冲突、已被删）：移进「未能同步」列表，由用户决定重推还是丢弃。
///
/// 看板级的建/改名/删除需要联网才有意义（服务器要分配 id），断网时直接提示。
final deckActionsProvider = Provider<DeckActions>((ref) => DeckActions(ref));
