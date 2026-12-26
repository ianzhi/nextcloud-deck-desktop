// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 应用内通知：窗口开着时在右上角浮一张小卡，像系统通知那样自己消失。
///
/// 它补的是系统通知管不到的两处：
/// - 有的平台/权限下系统通知根本弹不出来（Android 13+ 权限被拒、Linux 桌面
///   环境没有统一的通知服务），此时用户至少还能在应用里看到一条；
/// - 系统通知一旦被划掉就找不回来，而应用内这张卡点一下就能直接进卡片。
///
/// 只是「提示」，不是收件箱：最多同时浮 [maxVisible] 张，[ttl] 之后自己走，
/// 也不落盘——真正的历史在通知页那份列表里。
library;

/// 点一下这张卡去哪儿。
enum InAppNoticeAction {
  /// 只是提示，点了没有任何跳转。
  none,

  /// 跳到某张卡片（要带 [InAppNotice.boardId] / [InAppNotice.cardId]）。
  card,

  /// 打开「我的一天」，看今天和逾期的卡。
  myDay,

  /// 打开设置页（更新提示用：设置页底部就是「更新」分组）。
  settings,
}

/// 一条应用内通知。
class InAppNotice {
  const InAppNotice({
    required this.id,
    required this.title,
    this.body = '',
    this.action = InAppNoticeAction.none,
    this.boardId,
    this.cardId,
    required this.at,
  });

  /// 只在本地唯一，用来区分同时浮着的几张卡。
  final int id;
  final String title;

  /// 一行补充说明；空字符串表示不显示。
  final String body;
  final InAppNoticeAction action;
  final int? boardId;
  final int? cardId;
  final DateTime at;

  bool get hasTarget =>
      action == InAppNoticeAction.card && boardId != null && cardId != null;
}
