// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

DateTime? _parseDate(dynamic raw) {
  if (raw == null) return null;
  final text = raw.toString();
  if (text.isEmpty || text.toLowerCase() == 'null') return null;
  return DateTime.tryParse(text)?.toLocal();
}

/// 卡片的 owner 在接口里是 `{primaryKey, uid, displayname}`，老版本直接给 uid。
String _ownerOf(dynamic raw) {
  if (raw == null) return '';
  if (raw is Map) return (raw['uid'] ?? raw['primaryKey'] ?? '').toString();
  return raw.toString();
}

String? _formatDate(DateTime? value) => value?.toUtc().toIso8601String();

/// 布尔字段在 Deck 不同版本里可能是 true/false、1/0 或 "1"/"0"。
bool _asBool(dynamic raw, {bool fallback = false}) {
  if (raw == null) return fallback;
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  final text = raw.toString().toLowerCase();
  if (text == 'true' || text == '1') return true;
  if (text == 'false' || text == '0' || text.isEmpty) return false;
  return fallback;
}

/// 整数字段在 Deck 不同版本里可能是 9、"9"、null，都认。
int _asInt(dynamic raw, {int fallback = 0}) {
  if (raw == null) return fallback;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw.toString().trim()) ?? fallback;
}

/// Deck 的标签。颜色是十六进制串（不带 #），例如 "31CC7C"。
class DeckLabel {
  const DeckLabel({required this.id, required this.title, required this.color});

  final int id;
  final String title;
  final String color;

  factory DeckLabel.fromJson(Map<String, dynamic> json) => DeckLabel(
        id: (json['id'] as num?)?.toInt() ?? 0,
        title: json['title'] as String? ?? '',
        color: json['color'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'color': color};
}

/// Deck 卡片。字段与 Deck 的 card 结构一一对应，不做业务化包装。
/// 看板成员。Deck 没有独立的成员列表路由，名单来自看板详情的
/// `users` / `acl` / `owner`（见 [DeckBoard.assignableParticipants]）。
/// 卡片负责人存的是这里的 uid。
class DeckBoardParticipant {
  const DeckBoardParticipant({
    required this.uid,
    required this.displayName,
    this.owner = false,
  });

  final String uid;
  final String displayName;

  /// 看板拥有者。
  final bool owner;

  factory DeckBoardParticipant.fromJson(Map<String, dynamic> json) {
    final participant = json['participant'] is Map
        ? Map<String, dynamic>.from(json['participant'] as Map)
        : const <String, dynamic>{};
    final uid = (participant['uid'] ?? json['uid'] ?? '').toString();
    final name = (participant['displayname'] ?? json['displayname'] ?? '')
        .toString()
        .trim();
    return DeckBoardParticipant(
      uid: uid,
      displayName: name.isEmpty ? uid : name,
      owner: json['owner'] == true,
    );
  }

  Map<String, dynamic> toJson() =>
      {'uid': uid, 'displayname': displayName, 'owner': owner};
}

/// 派生列表的缓存：模型对象不可变，用 [Expando] 挂在实例上，
/// 不占字段、不影响 const 构造，也不会阻止对象被回收。
final Expando<List<DeckCard>> _activeCardsMemo = Expando('activeCards');
final Expando<List<DeckStack>> _activeStacksMemo = Expando('activeStacks');
final Expando<int> _activeCardCountMemo = Expando('activeCardCount');

class DeckCard {
  const DeckCard({
    required this.id,
    required this.stackId,
    required this.title,
    required this.description,
    required this.type,
    required this.order,
    required this.lastModified,
    required this.archived,
    this.owner = '',
    this.dueDate,
    this.done,
    this.labels = const [],
    this.assignedUsers = const [],
    this.commentCount = 0,
    this.commentsUnread = 0,
    this.overdue = false,
    this.attachmentCount = 0,
    this.color,
    this.attachments = const [],
  });

  final int id;
  final int stackId;
  final String title;
  final String description;
  final String type;
  final int order;

  /// 乐观锁字段：更新必须原样回传，否则 Deck 返回 409。
  final int lastModified;
  final bool archived;

  /// 卡片创建者的 uid。Deck 的更新接口把它当必填参数，缺了直接 400。
  final String owner;
  final DateTime? dueDate;
  final DateTime? done;
  final List<DeckLabel> labels;
  final List<String> assignedUsers;
  final int commentCount;

  /// 我没读过的评论条数（服务端按「上次看这张卡之后」算）。
  final int commentsUnread;

  /// 服务端算的「已逾期」：`duedate` 过了且没做完。本地不自己算，免得
  /// 客户端时钟和服务端差几小时时状态来回跳。
  final bool overdue;
  final int attachmentCount;

  /// 卡片上挂的文件（Deck 只把它们当引用，不下载内容）。
  final List<DeckAttachment> attachments;

  /// Deck 的卡片颜色：6 位十六进制、不带 `#`（例如 "FF0000"），未设置为 null。
  final String? color;

  factory DeckCard.fromJson(Map<String, dynamic> json, {int? fallbackStackId}) {
    return DeckCard(
      id: (json['id'] as num?)?.toInt() ?? 0,
      stackId: (json['stackId'] as num?)?.toInt() ?? fallbackStackId ?? 0,
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      type: json['type'] as String? ?? 'plain',
      order: (json['order'] as num?)?.toInt() ?? 0,
      lastModified: (json['lastModified'] as num?)?.toInt() ?? 0,
      archived: _asBool(json['archived']),
      owner: _ownerOf(json['owner']),
      dueDate: _parseDate(json['duedate']),
      done: _parseDate(json['done']),
      labels: (json['labels'] as List?)
              ?.whereType<Map>()
              .map((e) => DeckLabel.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
      assignedUsers: (json['assignedUsers'] as List?)
              ?.map((e) => e is Map
                  ? (e['participant']?['uid'] ?? '').toString()
                  : e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      commentCount: (json['commentsCount'] as num?)?.toInt() ?? 0,
      commentsUnread: (json['commentsUnread'] as num?)?.toInt() ?? 0,
      overdue: json['overdue'] == true,
      attachmentCount: (json['attachmentCount'] as num?)?.toInt() ?? 0,
      color: (json['color'] as String?)?.trim().isEmpty ?? true
          ? null
          : (json['color'] as String).trim(),
      attachments: (json['attachments'] as List?)
              ?.whereType<Map>()
              .map((e) => DeckAttachment.fromJson(Map<String, dynamic>.from(e)))
              .where((a) => !a.isDeleted)
              .toList() ??
          const [],
    );
  }

  DeckCard copyWith({
    int? id,
    int? stackId,
    String? title,
    String? description,
    int? order,
    bool? archived,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? done,
    bool clearDone = false,
    List<DeckLabel>? labels,
    List<String>? assignedUsers,
    String? color,
    bool clearColor = false,
    List<DeckAttachment>? attachments,
    int? attachmentCount,
  }) {
    return DeckCard(
      id: id ?? this.id,
      stackId: stackId ?? this.stackId,
      title: title ?? this.title,
      description: description ?? this.description,
      type: type,
      order: order ?? this.order,
      lastModified: lastModified,
      archived: archived ?? this.archived,
      owner: owner,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      done: clearDone ? null : (done ?? this.done),
      labels: labels ?? this.labels,
      assignedUsers: assignedUsers ?? this.assignedUsers,
      commentCount: commentCount,
      commentsUnread: commentsUnread,
      overdue: overdue,
      attachmentCount: attachmentCount ?? this.attachmentCount,
      attachments: attachments ?? this.attachments,
      color: clearColor ? null : (color ?? this.color),
    );
  }

  /// Deck 里 `done` 是「完成时间」而不是布尔值：有值即已完成。
  bool get isDone => done != null;

  bool get isOverdue {
    final d = dueDate;
    // 已完成的卡不再算过期，不然看板上会一直红着。
    return d != null && !archived && !isDone && d.isBefore(DateTime.now());
  }

  /// Deck 的 PUT 是全量覆盖，所以每次都要把当前字段一起发出去。
  ///
  /// `owner` 是必填项（Deck 1.19 的 `card_api#update` 签名里它没有默认值），
  /// 本地缓存里可能没有这个值，这时用当前登录用户兜底。
  Map<String, dynamic> toWriteBody({String ownerFallback = ''}) => {
        'id': id,
        'stackId': stackId,
        'title': title,
        'description': description,
        'type': type,
        'order': order,
        'duedate': _formatDate(dueDate),
        // Deck 的 update 只在请求里出现 `done` 时才处理它（OptionalNullableValue），
        // 所以完成时间必须每次都带：有值 = 已完成，null = 未完成。
        'done': _formatDate(done),
        'archived': archived,
        'lastModified': lastModified,
        'owner': owner.isNotEmpty ? owner : ownerFallback,
        // 标签在 Deck 里不是 PUT 的字段，得单独调 assignLabel / removeLabel。
        'labels': labels.map((l) => l.id).toList(),
        'color': color,
      };

  /// 本地缓存用的序列化，字段名与 [DeckCard.fromJson] 读的保持一致。
  Map<String, dynamic> toJson() => {
        'id': id,
        'stackId': stackId,
        'title': title,
        'description': description,
        'type': type,
        'order': order,
        'lastModified': lastModified,
        'archived': archived,
        'owner': owner,
        'duedate': _formatDate(dueDate),
        'done': _formatDate(done),
        'labels': labels.map((l) => l.toJson()).toList(),
        'assignedUsers': assignedUsers,
        'commentsCount': commentCount,
        'commentsUnread': commentsUnread,
        'overdue': overdue,
        'attachmentCount': attachmentCount,
        'color': color,
        'attachments': attachments.map((a) => a.toJson()).toList(),
      };
}

/// Deck 的列（Stack）。列本身也能归档。
class DeckStack {
  const DeckStack({
    required this.id,
    required this.title,
    required this.boardId,
    required this.order,
    this.archived = false,
    this.cards = const [],
  });

  final int id;
  final String title;
  final int boardId;
  final int order;
  final bool archived;
  final List<DeckCard> cards;

  /// 新建卡片时用的 order：接在这一列现有卡片后面（Deck 用整数排序）。
  int get nextCardOrder {
    var maxOrder = 0;
    for (final card in cards) {
      if (card.order > maxOrder) maxOrder = card.order;
    }
    return maxOrder + 1;
  }

  /// 未归档的卡片，按 order 排序。
  ///
  /// 结果按实例缓存：模型是不可变的，同一份 [DeckStack] 反复算同一个列表纯属浪费，
  /// 而看板一帧里会问好几次（列头张数、列表、拖拽虚影……）。列表只读，别改它。
  List<DeckCard> get activeCards {
    final cached = _activeCardsMemo[this];
    if (cached != null) return cached;
    final list = cards.where((c) => !c.archived).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    _activeCardsMemo[this] = list;
    return list;
  }

  DeckStack copyWith({
    int? id,
    String? title,
    int? order,
    bool? archived,
    List<DeckCard>? cards,
  }) =>
      DeckStack(
        id: id ?? this.id,
        title: title ?? this.title,
        boardId: boardId,
        order: order ?? this.order,
        archived: archived ?? this.archived,
        cards: cards ?? this.cards,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'boardId': boardId,
        'order': order,
        'archived': archived,
        'cards': cards.map((c) => c.toJson()).toList(),
      };

  factory DeckStack.fromJson(Map<String, dynamic> json, {int? boardId}) {
    final id = (json['id'] as num?)?.toInt() ?? 0;
    return DeckStack(
      id: id,
      title: json['title'] as String? ?? '',
      boardId: (json['boardId'] as num?)?.toInt() ?? boardId ?? 0,
      order: (json['order'] as num?)?.toInt() ?? 0,
      archived: _asBool(json['archived']),
      cards: (json['cards'] as List?)
              ?.whereType<Map>()
              .map((e) => DeckCard.fromJson(
                    Map<String, dynamic>.from(e),
                    fallbackStackId: id,
                  ))
              .toList() ??
          const [],
    );
  }
}

/// 看板的当前用户权限。`GET /boards/{id}` 的 `permissions` 段。
///
/// 老版本服务端没有这一段，缺字段一律当 false——宁可让管理入口不显示，
/// 也不要让没有权限的人点进一个必然 403 的页面。
class DeckBoardPermissions {
  const DeckBoardPermissions({
    this.read = false,
    this.edit = false,
    this.manage = false,
    this.share = false,
  });

  final bool read;
  final bool edit;
  final bool manage;
  final bool share;

  factory DeckBoardPermissions.fromJson(Map<String, dynamic> json) =>
      DeckBoardPermissions(
        read: _asBool(json['PERMISSION_READ']),
        edit: _asBool(json['PERMISSION_EDIT']),
        manage: _asBool(json['PERMISSION_MANAGE']),
        share: _asBool(json['PERMISSION_SHARE']),
      );

  Map<String, dynamic> toJson() => {
        'PERMISSION_READ': read,
        'PERMISSION_EDIT': edit,
        'PERMISSION_MANAGE': manage,
        'PERMISSION_SHARE': share,
      };
}

/// ACL 里参与者的种类。Deck 用整数标记：0 用户、1 组、7 Circle。
enum DeckAclType {
  user(0),
  group(1),
  circle(7);

  const DeckAclType(this.code);

  final int code;

  static DeckAclType fromCode(dynamic raw) {
    final code = _asInt(raw);
    for (final t in DeckAclType.values) {
      if (t.code == code) return t;
    }
    return DeckAclType.user;
  }
}

/// 看板的一条访问控制：某个用户/组/Circle 能做什么。
class DeckAcl {
  const DeckAcl({
    required this.id,
    required this.participantUid,
    required this.displayName,
    this.type = DeckAclType.user,
    this.permissionEdit = false,
    this.permissionShare = false,
    this.permissionManage = false,
    this.isOwner = false,
  });

  final int id;
  final DeckAclType type;
  final String participantUid;
  final String displayName;
  final bool permissionEdit;
  final bool permissionShare;
  final bool permissionManage;
  final bool isOwner;

  factory DeckAcl.fromJson(Map<String, dynamic> json) {
    final participant = json['participant'] is Map
        ? Map<String, dynamic>.from(json['participant'] as Map)
        : const <String, dynamic>{};
    final uid =
        (participant['uid'] ?? json['participant'] ?? json['uid'] ?? '')
            .toString();
    final name = (participant['displayname'] ?? json['displayname'] ?? '')
        .toString()
        .trim();
    return DeckAcl(
      id: _asInt(json['id']),
      type: DeckAclType.fromCode(json['type']),
      participantUid: uid,
      displayName: name.isEmpty ? uid : name,
      permissionEdit: _asBool(json['permissionEdit']),
      permissionShare: _asBool(json['permissionShare']),
      permissionManage: _asBool(json['permissionManage']),
      isOwner: _asBool(json['owner']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.code,
        'participant': participantUid,
        'displayname': displayName,
        'permissionEdit': permissionEdit,
        'permissionShare': permissionShare,
        'permissionManage': permissionManage,
        'owner': isOwner,
      };

  DeckAcl copyWith({
    bool? permissionEdit,
    bool? permissionShare,
    bool? permissionManage,
  }) =>
      DeckAcl(
        id: id,
        type: type,
        participantUid: participantUid,
        displayName: displayName,
        permissionEdit: permissionEdit ?? this.permissionEdit,
        permissionShare: permissionShare ?? this.permissionShare,
        permissionManage: permissionManage ?? this.permissionManage,
        isOwner: isOwner,
      );
}

/// 分享搜索的候选项（`files_sharing` 的 sharees 接口）。
///
/// Deck 的身份体系跟文件分享共用一套，所以加成员第一步是去
/// `sharees` 里搜人/组/Circle，再拿 `shareWith` 当 ACL 的 participant。
class DeckSharee {
  const DeckSharee({
    required this.label,
    required this.value,
    this.type = DeckAclType.user,
    this.hint = '',
  });

  final String label;

  /// 真正写进 ACL 的 participant 值（用户 uid / 组 id / Circle id）。
  final String value;
  final DeckAclType type;

  /// 同名区分用的补充说明，例如邮箱或组描述，可能为空。
  final String hint;

  factory DeckSharee.fromJson(Map<String, dynamic> json, DeckAclType type) {
    final rawValue = json['value'];
    final value = rawValue is Map
        ? (rawValue['shareWith'] ?? rawValue['share'] ?? '').toString()
        : (rawValue ?? json['shareWith'] ?? '').toString();
    return DeckSharee(
      label: (json['label'] ?? value).toString(),
      value: value,
      type: type,
      hint: (json['subline'] ?? json['hint'] ?? '').toString(),
    );
  }
}

/// 板级设置。写入走 `POST /ocs/v2.php/apps/deck/api/v1.0/config/{boardId}/{key}`，
/// 读回时是 `GET /boards/{id}` 里的 `settings` 段。
class DeckBoardSettings {
  const DeckBoardSettings({
    this.notifyDue = 'off',
    this.calendar = false,
    this.cardIdBadge = false,
    this.cardDetailsInModal = false,
  });

  /// `off` / `assigned` / `all`。
  final String notifyDue;
  final bool calendar;
  final bool cardIdBadge;
  final bool cardDetailsInModal;

  factory DeckBoardSettings.fromJson(Map<String, dynamic> json) {
    final raw = (json['notify-due'] ?? '').toString().trim().toLowerCase();
    return DeckBoardSettings(
      notifyDue:
          raw == 'assigned' || raw == 'all' || raw == 'off' ? raw : 'off',
      calendar: _asBool(json['calendar']),
      cardIdBadge: _asBool(json['cardIdBadge']),
      cardDetailsInModal: _asBool(json['cardDetailsInModal']),
    );
  }

  Map<String, dynamic> toJson() => {
        'notify-due': notifyDue,
        'calendar': calendar,
        'cardIdBadge': cardIdBadge,
        'cardDetailsInModal': cardDetailsInModal,
      };
}

/// Deck 看板。列表接口不返回 stacks，详情接口才带 stacks + cards + labels。
class DeckBoard {
  const DeckBoard({
    required this.id,
    required this.title,
    this.color = '',
    this.archived = false,
    this.labels = const [],
    this.stacks = const [],
    this.deletedAt,
    this.ownerUid = '',
    this.permissions = const DeckBoardPermissions(),
    this.acl = const [],
    this.members = const [],
    this.settings = const DeckBoardSettings(),
  });

  final int id;
  final String title;
  final String color;
  final bool archived;

  /// 看板拥有者的 uid。列表接口有时省掉，省掉时是空串。
  final String ownerUid;

  /// 当前登录用户在这个板上的权限。老服务端没有这段，缺省全为 false。
  final DeckBoardPermissions permissions;

  /// 访问控制列表：谁被授予了什么权限。
  final List<DeckAcl> acl;

  /// 板上的成员（`users` 段），用于选负责人和显示头像。
  final List<DeckBoardParticipant> members;
  final DeckBoardSettings settings;

  bool get canManage => permissions.manage;
  bool get canShare => permissions.share;
  bool get canEdit => permissions.edit;

  /// 可指派到卡片的成员：服务端 `users` 为主，用户型 ACL 与 owner 补漏，
  /// 按 uid 去重并修正 owner 标记。
  ///
  /// 组（[DeckAclType.group]）和 Circle 是共享主体，但不能作为单个负责人
  /// 指派给卡片，因此不在此列；它们的具体成员由服务端在 `users` 中展开。
  List<DeckBoardParticipant> get assignableParticipants {
    final byUid = <String, DeckBoardParticipant>{};

    void put(String uid, String displayName, {bool owner = false}) {
      if (uid.isEmpty) return;
      final old = byUid[uid];
      final incoming = displayName.trim();
      final oldName = old?.displayName ?? '';
      // 兜底来源常把 uid 当名字传入：只有拿到「不等于 uid 的真实昵称」才
      // 覆盖，否则保留已有名字，最后才回落到 uid。
      final name = (incoming.isNotEmpty && incoming != uid)
          ? incoming
          : (oldName.isNotEmpty ? oldName : uid);
      final isOwner = owner || uid == ownerUid || (old?.owner ?? false);
      byUid[uid] = DeckBoardParticipant(
        uid: uid,
        displayName: name,
        owner: isOwner,
      );
    }

    for (final m in members) {
      put(m.uid, m.displayName, owner: m.owner);
    }
    for (final a in acl) {
      if (a.type == DeckAclType.user) {
        put(a.participantUid, a.displayName, owner: a.isOwner);
      }
    }
    if (ownerUid.isNotEmpty) put(ownerUid, ownerUid, owner: true);
    return byUid.values.toList(growable: false);
  }

  /// Deck 删看板是软删除，`deletedAt` 有值就表示它躺在服务器回收站里。
  /// 正常清单里的看板恒为 null。
  final DateTime? deletedAt;
  final List<DeckLabel> labels;
  final List<DeckStack> stacks;

  int get activeCardCount {
    final cached = _activeCardCountMemo[this];
    if (cached != null) return cached;
    final count = stacks.fold(0, (sum, s) => sum + s.activeCards.length);
    _activeCardCountMemo[this] = count;
    return count;
  }

  List<DeckStack> get activeStacks {
    final cached = _activeStacksMemo[this];
    if (cached != null) return cached;
    final list = stacks.where((s) => !s.archived).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    _activeStacksMemo[this] = list;
    return list;
  }

  DeckBoard copyWith({
    String? title,
    String? color,
    bool? archived,
    List<DeckLabel>? labels,
    List<DeckStack>? stacks,
    String? ownerUid,
    DeckBoardPermissions? permissions,
    List<DeckAcl>? acl,
    List<DeckBoardParticipant>? members,
    DeckBoardSettings? settings,
  }) =>
      DeckBoard(
        id: id,
        title: title ?? this.title,
        color: color ?? this.color,
        archived: archived ?? this.archived,
        deletedAt: deletedAt,
        labels: labels ?? this.labels,
        stacks: stacks ?? this.stacks,
        ownerUid: ownerUid ?? this.ownerUid,
        permissions: permissions ?? this.permissions,
        acl: acl ?? this.acl,
        members: members ?? this.members,
        settings: settings ?? this.settings,
      );

  DeckStack? stackById(int? id) {
    if (id == null) return null;
    for (final stack in stacks) {
      if (stack.id == id) return stack;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'color': color,
        'archived': archived,
        if (deletedAt != null)
          'deletedAt': deletedAt!.millisecondsSinceEpoch ~/ 1000,
        'labels': labels.map((l) => l.toJson()).toList(),
        'stacks': stacks.map((s) => s.toJson()).toList(),
        'ownerUid': ownerUid,
        'permissions': permissions.toJson(),
        'acl': acl.map((a) => a.toJson()).toList(),
        'members': members.map((m) => m.toJson()).toList(),
        'settings': settings.toJson(),
      };

  factory DeckBoard.fromJson(Map<String, dynamic> json,
      {bool withStacks = true}) {
    final id = (json['id'] as num?)?.toInt() ?? 0;
    // 服务端给的是整数秒，但不同版本/序列化下可能是字符串，都认。
    final rawDeleted = json['deletedAt'];
    final deleted = rawDeleted is num
        ? rawDeleted.toInt()
        : int.tryParse('${rawDeleted ?? ''}') ?? 0;
    return DeckBoard(
      id: id,
      title: json['title'] as String? ?? '',
      color: json['color'] as String? ?? '',
      archived: _asBool(json['archived']),
      deletedAt: deleted > 0
          ? DateTime.fromMillisecondsSinceEpoch(deleted * 1000)
          : null,
      labels: (json['labels'] as List?)
              ?.whereType<Map>()
              .map((e) => DeckLabel.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
      // 服务端给 `owner`，本地缓存往返给 `ownerUid`，两个都认。
      ownerUid: _ownerOf(json['owner'] ?? json['ownerUid']),
      permissions: json['permissions'] is Map
          ? DeckBoardPermissions.fromJson(
              Map<String, dynamic>.from(json['permissions'] as Map))
          : const DeckBoardPermissions(),
      acl: (json['acl'] as List?)
              ?.whereType<Map>()
              .map((e) => DeckAcl.fromJson(Map<String, dynamic>.from(e)))
              .where((a) => a.participantUid.isNotEmpty)
              .toList() ??
          const [],
      members: ((json['users'] ?? json['members']) as List?)
              ?.whereType<Map>()
              .map((e) => DeckBoardParticipant.fromJson(
                  Map<String, dynamic>.from(e)))
              .where((m) => m.uid.isNotEmpty)
              .toList() ??
          const [],
      settings: json['settings'] is Map
          ? DeckBoardSettings.fromJson(
              Map<String, dynamic>.from(json['settings'] as Map))
          : const DeckBoardSettings(),
      stacks: !withStacks
          ? const []
          : ((json['stacks'] as List?)
                  ?.whereType<Map>()
                  .map((e) => DeckStack.fromJson(
                        Map<String, dynamic>.from(e),
                        boardId: id,
                      ))
                  .toList() ??
              const []),
    );
  }
}

/// Deck 卡片评论。
///
/// 走的是 OCS 路由：`/ocs/v2.php/apps/deck/api/v1.0/cards/{cardId}/comments`。
/// `parentId` 非 0 表示这是对另一条评论的回复。
class DeckComment {
  const DeckComment({
    required this.id,
    required this.cardId,
    required this.message,
    required this.actorId,
    required this.actorDisplayName,
    this.parentId = 0,
    this.createdAt,
    this.pending = false,
  });

  final int id;
  final int cardId;
  final String message;
  final String actorId;
  final String actorDisplayName;
  final int parentId;
  final DateTime? createdAt;

  /// 本地新建、还没推送成功（id 为负数）的评论。
  final bool pending;

  factory DeckComment.fromJson(Map<String, dynamic> json, {int? cardId}) =>
      DeckComment(
        id: (json['id'] as num?)?.toInt() ?? 0,
        cardId: (json['cardId'] as num?)?.toInt() ?? cardId ?? 0,
        message: json['message'] as String? ?? '',
        actorId: (json['actorId'] ?? json['actor'] ?? '').toString(),
        actorDisplayName:
            (json['actorDisplayName'] as String?)?.trim().isNotEmpty ?? false
                ? (json['actorDisplayName'] as String).trim()
                : (json['actorId'] ?? '').toString(),
        parentId: (json['parentId'] as num?)?.toInt() ??
            (json['replyTo'] as num?)?.toInt() ??
            0,
        createdAt: _parseDate(json['creationDateTime'] ?? json['createdAt']),
        pending: ((json['id'] as num?)?.toInt() ?? 0) < 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'cardId': cardId,
        'message': message,
        'actorId': actorId,
        'actorDisplayName': actorDisplayName,
        'parentId': parentId,
        'creationDateTime': _formatDate(createdAt),
      };
}

/// 活动流里的一条（来自 Nextcloud 活动应用的 Deck 流）。
///
/// Deck 自己不带 activity 接口，数据在
/// `/ocs/v2.php/apps/activity/api/v2/activity/deck`。
class DeckActivity {
  const DeckActivity({
    required this.id,
    required this.subject,
    required this.user,
    required this.datetime,
    this.objects = const {},
  });

  final int id;
  final String subject;
  final String user;
  final DateTime? datetime;

  /// `subject_rich` 里带的对象：board / stack / card 各自的 id 与链接。
  final Map<String, DeckActivityObject> objects;

  factory DeckActivity.fromJson(Map<String, dynamic> json) {
    final objects = <String, DeckActivityObject>{};
    final rich = json['subject_rich'];
    if (rich is List && rich.length > 1) {
      final params = rich[1];
      if (params is Map) {
        for (final entry in params.entries) {
          final value = entry.value;
          if (value is Map && value['type'] is String) {
            objects['${entry.key}'] = DeckActivityObject(
              type: value['type'] as String,
              id: _looseInt(value['id']),
              name: value['name'] as String? ?? '',
              link: value['link'] as String?,
            );
          }
        }
      }
    }
    return DeckActivity(
      id: (json['activity_id'] as num?)?.toInt() ?? 0,
      subject: (json['subject'] as String? ?? '').replaceAll('*', ''),
      user: (json['user'] as String? ?? ''),
      datetime: _parseDate(json['datetime']),
      objects: objects,
    );
  }

  /// 活动里提到的卡片/看板 id，用来判断这条是不是关于当前卡片。
  DeckActivityObject? get card => objects['card'];
  DeckActivityObject? get board => objects['board'];
  DeckActivityObject? get stack => objects['stack'];
}

/// 服务器有的接口给数字、有的给字符串（活动里的对象 id 就是字符串），统一成 int。
int? _looseInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

class DeckActivityObject {
  const DeckActivityObject({
    required this.type,
    required this.name,
    this.id,
    this.link,
  });

  final String type;
  final int? id;
  final String name;
  final String? link;
}

/// 卡片上的附件。`type` 是 `file`（指向网盘里的一个文件）或 `deck_file`（Deck 自己存的）。
class DeckAttachment {
  const DeckAttachment({
    required this.id,
    required this.cardId,
    this.type = 'file',
    this.fileName = '',
    this.path,
    this.mimeType,
    this.size,
    this.createdAt,
    this.createdBy,
    this.deletedAt,
  });

  final int id;
  final int cardId;
  final String type;
  final String fileName;

  /// 网盘里的路径，`deck_file` 类型没有这个字段。
  final String? path;
  final String? mimeType;
  final int? size;
  final DateTime? createdAt;
  final String? createdBy;

  /// Deck 删附件是软删除：记录还在列表里，只是打了时间戳。UI 要过滤掉。
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  factory DeckAttachment.fromJson(Map<String, dynamic> json) {
    // 服务器返回的形状不统一：
    //   deck_file 上传的文件 → data 是文件名字符串，大小/类型在 extendedData 里；
    //   从网盘挑的文件       → data 是 {filename, path, ...} 这样的对象。
    final data = json['data'];
    final extended = json['extendedData'];
    final dataMap = data is Map
        ? Map<String, dynamic>.from(data)
        : const <String, dynamic>{};
    final extMap = extended is Map
        ? Map<String, dynamic>.from(extended)
        : const <String, dynamic>{};
    final info = extMap['info'] is Map
        ? Map<String, dynamic>.from(extMap['info'] as Map)
        : const <String, dynamic>{};

    final fileName = switch (data) {
      String s when s.isNotEmpty => s,
      _ => (dataMap['filename'] ??
              extMap['filename'] ??
              info['basename'] ??
              json['name'] ??
              '')
          .toString(),
    };

    return DeckAttachment(
      id: (json['id'] as num?)?.toInt() ?? 0,
      cardId: _looseInt(json['cardId']) ?? 0,
      type: json['type'] as String? ?? 'file',
      fileName: fileName,
      path: (dataMap['path'] ?? extMap['path'])?.toString(),
      mimeType: (json['mimetype'] ??
              extMap['mimetype'] ??
              dataMap['mimetype'] ??
              info['mimetype'])
          ?.toString(),
      size:
          _looseInt(json['size'] ?? extMap['filesize'] ?? dataMap['filesize']),
      createdAt: _parseDate(json['createdAt']),
      createdBy:
          (json['createdBy'] ?? info['attachmentCreator']?['id'])?.toString(),
      deletedAt: _parseDate(json['deletedAt']),
    );
  }

  bool get isImage {
    final t = mimeType ?? '';
    return t.startsWith('image/');
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'cardId': cardId,
        'type': type,
        'data': {'filename': fileName, if (path != null) 'path': path},
        'mimetype': mimeType,
        'size': size,
        'createdAt': createdAt?.toIso8601String(),
        'createdBy': createdBy,
        'deletedAt': deletedAt?.toIso8601String(),
      };
}
