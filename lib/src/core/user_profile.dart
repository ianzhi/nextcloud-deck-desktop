// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 用户资料与在线状态。
///
/// 这两块都来自 Nextcloud 本体（不是 Deck）：资料是 `/ocs/v2.php/cloud/user`
/// 那份只读快照，状态是 `user_status` 应用的接口。放在 core 层是因为它们
/// 和看板模型没有关系——换台服务器、换套 Deck 版本，这两个接口的形状不变。
library;

/// 在线状态的四档。`offline` 不在这四档里：那是服务器按活跃度自己算出来的，
/// 用户选不了（选「隐身」显示出来的就是它）。
enum UserPresence { online, away, dnd, invisible, offline }

extension UserPresenceX on UserPresence {
  /// 接口里用的字符串（`statusType` / `status`）。
  String get wire => switch (this) {
        UserPresence.online => 'online',
        UserPresence.away => 'away',
        UserPresence.dnd => 'dnd',
        UserPresence.invisible => 'invisible',
        UserPresence.offline => 'offline',
      };

  /// 用户能选的四档（弹窗里列的就是这四个）。
  static const List<UserPresence> selectable = [
    UserPresence.online,
    UserPresence.away,
    UserPresence.dnd,
    UserPresence.invisible,
  ];
}

/// 能从接口里解析出来的四档；认不出的（新版本加了档位）按 [online] 处理。
UserPresence parseUserPresence(Object? raw) {
  switch (raw?.toString().trim().toLowerCase()) {
    case 'away':
      return UserPresence.away;
    case 'dnd':
      return UserPresence.dnd;
    case 'invisible':
      return UserPresence.invisible;
    case 'offline':
      return UserPresence.offline;
    default:
      return UserPresence.online;
  }
}

/// 个人资料快照（`GET /ocs/v2.php/cloud/user`）。
///
/// 只读：Nextcloud 改这些字段要求「密码确认」，用应用密码做不到，
/// 所以客户端只负责展示 + 给一个跳到服务器网页的入口。
class UserProfile {
  const UserProfile({
    required this.id,
    required this.displayName,
    this.email,
    this.phone,
    this.address,
    this.website,
    this.twitter,
    this.bluesky,
    this.fediverse,
    this.organisation,
    this.role,
    this.headline,
    this.biography,
    this.pronouns,
    this.language,
    this.locale,
    this.timezone,
    this.groups = const [],
    this.quotaUsedBytes,
    this.quotaTotalBytes,
    this.lastLogin,
    this.profileEnabled = true,
    this.avatarScope,
  });

  /// 用户 id（登录名），不是显示名。
  final String id;

  /// 显示名；服务端没设时就是 id。
  final String displayName;

  final String? email;
  final String? phone;
  final String? address;
  final String? website;
  final String? twitter;
  final String? bluesky;
  final String? fediverse;
  final String? organisation;
  final String? role;
  final String? headline;
  final String? biography;
  final String? pronouns;

  /// 例如 `zh_CN`。
  final String? language;
  final String? locale;

  /// 例如 `Asia/Shanghai`。
  final String? timezone;

  /// 所在的组（`admin` 也在这里）。
  final List<String> groups;

  final int? quotaUsedBytes;

  /// 配额上限；Nextcloud 用负数表示「不限」（实测 `-3`）。
  final int? quotaTotalBytes;

  final DateTime? lastLogin;

  /// 用户是否公开了自己的资料页。
  final bool profileEnabled;

  /// 头像的可见范围（`v2-federated` 这类），图上不展示，留着备查。
  final String? avatarScope;

  bool get quotaUnlimited => quotaTotalBytes == null || quotaTotalBytes! < 0;

  /// 配额使用比例 0..1；无限配额时返回 null（画进度条时用「满底色」表示不限）。
  double? get quotaRatio {
    final total = quotaTotalBytes;
    if (total == null || total <= 0) return null;
    final used = quotaUsedBytes ?? 0;
    return (used / total).clamp(0.0, 1.0);
  }

  /// 当前用户是不是管理员（在 `admin` 组里）。只在一处显示「管理员」用得上。
  bool get isAdmin =>
      groups.any((group) => group.trim().toLowerCase() == 'admin');

  /// 解析 `cloud/user` 返回的 `ocs.data`。
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final id = _text(json['id']) ?? _text(json['uid']) ?? '';
    final display = _text(json['displayname']) ?? _text(json['display-name']);
    final quota = json['quota'];
    final groupsRaw = json['groups'];
    return UserProfile(
      id: id,
      displayName: display ?? id,
      email: _text(json['email']),
      phone: _text(json['phone']),
      address: _text(json['address']),
      website: _text(json['website']),
      twitter: _text(json['twitter']),
      bluesky: _text(json['bluesky']),
      fediverse: _text(json['fediverse']),
      organisation: _text(json['organisation']),
      role: _text(json['role']),
      headline: _text(json['headline']),
      biography: _text(json['biography']),
      pronouns: _text(json['pronouns']),
      language: _text(json['language']),
      locale: _text(json['locale']),
      timezone: _text(json['timezone']),
      groups: groupsRaw is List
          ? groupsRaw
              .map((value) => value?.toString().trim() ?? '')
              .where((value) => value.isNotEmpty)
              .toList(growable: false)
          : const [],
      quotaUsedBytes: _int(quota is Map ? quota['used'] : null),
      quotaTotalBytes: _int(quota is Map ? quota['total'] : null),
      lastLogin: _time(json['lastLoginTimestamp']) ??
          _time(json['firstLoginTimestamp']),
      profileEnabled:
          json['profile_enabled'] != '0' && json['profile_enabled'] != false,
      avatarScope: _text(json['avatarScope']),
    );
  }

  static String? _text(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  static int? _int(Object? value) {
    if (value is num) return value.toInt();
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return null;
    return int.tryParse(text);
  }

  static DateTime? _time(Object? value) {
    final seconds = _int(value);
    if (seconds == null || seconds <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  }
}

/// 在线状态 + 状态消息（`user_status` 应用）。
class UserStatus {
  const UserStatus({
    required this.presence,
    this.message,
    this.icon,
    this.clearAt,
    this.messageIsPredefined = false,
    this.statusIsUserDefined = true,
  });

  final UserPresence presence;

  /// 自定义状态消息正文（例如「专注中」）。
  final String? message;

  /// 状态消息前面那个 emoji。
  final String? icon;

  /// 到点自动清掉状态消息；null 表示一直挂着。
  final DateTime? clearAt;

  final bool messageIsPredefined;

  /// false 表示这个状态是服务器按「多久没活动」自动判的，不是用户选的。
  final bool statusIsUserDefined;

  bool get hasMessage => (message ?? '').trim().isNotEmpty;

  /// 弹窗里显示的当前档位：自动判成离线时不预选任何一项。
  UserPresence? get selectablePresence =>
      presence == UserPresence.offline ? null : presence;

  UserStatus copyWith({
    UserPresence? presence,
    String? message,
    String? icon,
    DateTime? clearAt,
    bool clearMessage = false,
    bool clearSchedule = false,
  }) {
    return UserStatus(
      presence: presence ?? this.presence,
      message: clearMessage ? null : (message ?? this.message),
      icon: clearMessage ? null : (icon ?? this.icon),
      clearAt: clearSchedule ? null : (clearAt ?? this.clearAt),
      messageIsPredefined: messageIsPredefined,
      statusIsUserDefined: statusIsUserDefined,
    );
  }

  factory UserStatus.fromJson(Map<String, dynamic> json) {
    final clearAtSeconds =
        json['clearAt'] is num ? (json['clearAt'] as num).toInt() : null;
    final message = json['message']?.toString().trim() ?? '';
    final icon = json['icon']?.toString().trim() ?? '';
    return UserStatus(
      presence: parseUserPresence(json['status']),
      message: message.isEmpty ? null : message,
      icon: icon.isEmpty || icon == 'null' ? null : icon,
      clearAt: clearAtSeconds == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(clearAtSeconds * 1000),
      messageIsPredefined: json['messageIsPredefined'] == true,
      statusIsUserDefined: json['statusIsUserDefined'] != false,
    );
  }
}
