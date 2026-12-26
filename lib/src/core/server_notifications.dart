// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Nextcloud 通知（notifications 应用）的数据与纯逻辑。
///
/// 通知是服务端"推给我"的东西：卡片到期、被指派、有人评论、被提到……
/// 移动端没法常驻长连接，所以两条路都用：`notify_push` 的 WebSocket 一到
/// 消息就立刻拉一次，拉不到就按 [notificationPollInterval] 轮询。真正的
/// 内容始终从 OCS 接口读，推送只当"该去拉一次"的信号。
library;

/// 通知上的一个可点动作（Nextcloud v2 item 的 `actions` 数组）。
///
/// 服务端把「接受 / 拒绝 / 在浏览器打开」这类交互塞在这里：看板共享邀请、
/// 日程邀请、Talk 来电都是这条路。只有 `type` 是 GET / POST / DELETE 且
/// 链接指向通知自己的 ocs 接口时，我们才能在应用内直接执行；其余（要带
/// 参数的、指向别的应用的）交给浏览器，别猜参数。
class NotificationAction {
  const NotificationAction({
    required this.label,
    required this.link,
    required this.type,
    this.primary = false,
  });

  /// 按钮文案，服务端已按语言渲染。
  final String label;

  /// 相对（`/ocs/...`）或绝对地址。
  final String link;

  /// GET / POST / DELETE，大写。
  final String type;

  /// 服务端指定这个是不是主要动作（画成实心按钮）。
  final bool primary;

  /// 该走浏览器而不是在应用内直接发请求：动词不认识，或者链接不是绝对/相对
  /// 的普通路径（比如带 query 参数的动作、指向外部站点）。
  bool get needsBrowser {
    final verb = type.toUpperCase();
    if (verb != 'GET' && verb != 'POST' && verb != 'DELETE') return true;
    return link.trim().isEmpty;
  }

  factory NotificationAction.fromJson(Map<String, dynamic> json) =>
      NotificationAction(
        label: (json['label'] ?? '').toString(),
        link: (json['link'] ?? '').toString(),
        type: (json['type'] ?? 'GET').toString().toUpperCase(),
        primary: json['primary'] == true || json['primary'] == 1,
      );

  Map<String, Object?> toJson() => {
        'label': label,
        'link': link,
        'type': type,
        'primary': primary,
      };
}

/// 一条服务端通知。
class ServerNotification {
  const ServerNotification({
    required this.id,
    required this.app,
    required this.datetime,
    required this.subject,
    required this.message,
    this.link,
    this.objectType,
    this.objectId,
    this.actions = const [],
  });

  /// 通知 id（服务端自增，越大越新）。
  final int id;

  /// 产生它的应用，Deck 的通知是 `deck`。
  final String app;
  final DateTime datetime;

  /// 已经带好可读文案（服务端按当前语言渲染好的）。
  final String subject;

  /// 补充说明，通常是空串。
  final String message;

  /// 详情页链接，Deck 卡片是 `.../apps/deck/board/{boardId}/card/{cardId}`。
  final String? link;
  final String? objectType;
  final String? objectId;

  /// 询问式通知的按钮。老服务端/普通通知这里是空的。
  final List<NotificationAction> actions;

  /// 有没有需要用户点头的动作——列表顶部那行「有 N 条等你处理」靠它算。
  bool get hasActions => actions.any((a) => a.label.trim().isNotEmpty);

  factory ServerNotification.fromJson(Map<String, dynamic> json) {
    final raw = json['datetime'];
    return ServerNotification(
      id: int.tryParse('${json['notification_id'] ?? ''}') ?? 0,
      app: (json['app'] ?? '').toString(),
      datetime: DateTime.tryParse('${raw ?? ''}')?.toLocal() ?? DateTime(1970),
      subject: (json['subject'] ?? '').toString(),
      message: (json['message'] ?? '').toString(),
      link: (json['link'] is String && (json['link'] as String).isNotEmpty)
          ? json['link'] as String
          : null,
      objectType: json['object_type']?.toString(),
      objectId: json['object_id']?.toString(),
      actions: (json['actions'] is List)
          ? (json['actions'] as List)
              .whereType<Map>()
              .map((raw) =>
                  NotificationAction.fromJson(Map<String, dynamic>.from(raw)))
              .where((a) => a.label.trim().isNotEmpty)
              .toList()
          : const [],
    );
  }
}

/// 一次拉取的结果：304 时 [items] 为空、[notModified] 为真。
class NotificationFeed {
  const NotificationFeed({
    this.items = const [],
    this.etag,
    this.notModified = false,
  });

  final List<ServerNotification> items;
  final String? etag;
  final bool notModified;
}

/// 从卡片链接里认出看板与卡片。
///
/// 只认 `board/{boardId}/card/{cardId}` 这一段：通知里的链接可能带语言前缀、
/// 也可能指向别的东西（比如看板本身），认不出来就当没有跳转目标。
(int boardId, int cardId)? cardLinkTarget(String? link) {
  if (link == null) return null;
  final match = RegExp(r'/apps/deck/board/(\d+)/card/(\d+)').firstMatch(link);
  if (match == null) return null;
  final boardId = int.tryParse(match.group(1)!);
  final cardId = int.tryParse(match.group(2)!);
  if (boardId == null || cardId == null) return null;
  return (boardId, cardId);
}

/// 筛出没见过的通知，按 id 从小到大（先来的先弹，顺序不乱）。
///
/// [seen] 由调用方维护；首次同步时应该把已有通知全塞进 [seen]，否则装完
/// 应用就被历史通知刷屏。
List<ServerNotification> unseenNotifications(
  Iterable<ServerNotification> items,
  Set<int> seen,
) {
  final fresh = items.where((n) => !seen.contains(n.id)).toList()
    ..sort((a, b) => a.id.compareTo(b.id));
  return fresh;
}

/// 通知弹出来时的标题：服务端文案就是完整一句话，别再拼应用名。
String notificationTitleOf(ServerNotification n) =>
    n.subject.trim().isEmpty ? n.app : n.subject.trim();

/// 正文只用服务端给的补充说明；但 Deck 的通知文案常常为空，所以退回应用名。
String notificationBodyOf(ServerNotification n) {
  final message = n.message.trim();
  if (message.isNotEmpty) return message;
  return n.app.isEmpty ? '' : n.app;
}
