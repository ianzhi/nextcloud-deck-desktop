// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// 账号类型：连接服务器的常规账号，或完全留在本机的「本地空间」。
///
/// 本地空间没有 baseUrl / 凭据，数据落在按账号 id 隔离的同一个本地缓存库里，
/// 不进待同步队列、不发任何网络请求；后续可通过迁移向导上传并转换为服务器账号。
enum AccountKind { server, local }

/// 一个已登录的 Nextcloud 账号（或一个纯本地空间）。
///
/// 认证走应用专用密码 + HTTP Basic；应用密码由 Login Flow v2 自动下发，
/// 长期有效（除非用户在 Nextcloud 里手动撤销）。
class DeckAccount {
  const DeckAccount({
    required this.id,
    required this.baseUrl,
    required this.username,
    required this.appPassword,
    this.displayName,
    this.lastBoardId,
    this.kind = AccountKind.server,
    this.color,
  });

  /// 服务器 + 用户名的稳定标识，用于持久化里定位某个账号。
  static String makeId(String baseUrl, String username) =>
      '${baseUrl.toLowerCase()}|${username.toLowerCase()}';

  /// 纯本地空间 id 前缀，同时作为缓存目录名的一部分。
  static String localIdOf(String unique) => 'local:$unique';

  final String id;
  final String baseUrl;
  final String username;
  final String appPassword;

  /// Nextcloud 里的显示名（`displayname`），取不到就退回用户名。
  final String? displayName;

  /// 该账号上次打开的看板，只用来恢复现场，不是「唯一看板」这种业务假设。
  final int? lastBoardId;

  final AccountKind kind;

  /// 本地空间的标识色（形如 `5B5BD6`，不带 `#`）；服务器账号暂不使用。
  final String? color;

  bool get isLocal => kind == AccountKind.local;

  bool get hasCredentials =>
      kind == AccountKind.server &&
      baseUrl.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      appPassword.isNotEmpty;

  /// 主动「退出但保留本机数据」的服务器账号：id、缓存库与待发队列都没变，
  /// 只是密码被清空。
  ///
  /// 刻意**不**把它翻成 [AccountKind.local]：写路径（`ActionsBase._isLocal`）
  /// 只认真正的本机空间，若这里返回 local，退出期间的新改动将不再进 pending
  /// 队列，重登后无法续传。UI 用「待重连」标签把它和从未上云的本机空间区分开。
  bool get isOfflineCopy =>
      kind == AccountKind.server &&
      baseUrl.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      appPassword.isEmpty;

  /// 服务器账号当前没有可用凭证（主动退出保留，或异常数据缺密码）。
  bool get needsReauth => kind == AccountKind.server && !hasCredentials;

  /// 新建一个纯本地空间。id 由调用方保证唯一。
  factory DeckAccount.local({
    required String id,
    required String name,
    String? color,
    int? lastBoardId,
  }) =>
      DeckAccount(
        id: id,
        baseUrl: '',
        username: '',
        appPassword: '',
        displayName: name,
        lastBoardId: lastBoardId,
        kind: AccountKind.local,
        color: color,
      );

  String get label => (displayName != null && displayName!.trim().isNotEmpty)
      ? displayName!.trim()
      : username;

  String get host {
    final uri = Uri.tryParse(baseUrl);
    return uri != null && uri.host.isNotEmpty ? uri.host : baseUrl;
  }

  /// 值相等。Riverpod 的 provider 默认按 `==` 判断要不要通知下游，
  /// 不实现这个的话，每次 `_save()` 都会造出新对象，把客户端、看板流
  /// 全部重建成 loading —— 表现就是「点一下同一个看板，列和卡片闪一下」。
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeckAccount &&
          id == other.id &&
          baseUrl == other.baseUrl &&
          username == other.username &&
          appPassword == other.appPassword &&
          displayName == other.displayName &&
          lastBoardId == other.lastBoardId &&
          kind == other.kind &&
          color == other.color;

  @override
  int get hashCode => Object.hash(
        id,
        baseUrl,
        username,
        appPassword,
        displayName,
        lastBoardId,
        kind,
        color,
      );

  DeckAccount copyWith({
    String? baseUrl,
    String? username,
    String? appPassword,
    String? displayName,
    int? lastBoardId,
    AccountKind? kind,
    String? color,
    bool clearLastBoard = false,
    bool clearDisplayName = false,
  }) {
    return DeckAccount(
      id: id,
      baseUrl: baseUrl ?? this.baseUrl,
      username: username ?? this.username,
      // 传空串即显式清空密码（退出保留）；null 才保留原值。
      appPassword: appPassword ?? this.appPassword,
      displayName: clearDisplayName ? null : (displayName ?? this.displayName),
      lastBoardId: clearLastBoard ? null : (lastBoardId ?? this.lastBoardId),
      kind: kind ?? this.kind,
      color: color ?? this.color,
    );
  }

  Map<String, dynamic> toJson({bool includeSecret = true}) => {
        'id': id,
        'kind': kind.name,
        'baseUrl': baseUrl,
        'username': username,
        if (includeSecret) 'appPassword': appPassword,
        'displayName': displayName,
        'lastBoardId': lastBoardId,
        if (color != null) 'color': color,
      };

  factory DeckAccount.fromJson(Map<String, dynamic> json) {
    final baseUrl = json['baseUrl'] as String? ?? '';
    final username = json['username'] as String? ?? '';
    return DeckAccount(
      id: json['id'] as String? ?? DeckAccount.makeId(baseUrl, username),
      kind: AccountKind.values.firstWhere(
        (k) => k.name == json['kind'],
        orElse: () => AccountKind.server,
      ),
      baseUrl: baseUrl,
      username: username,
      appPassword: json['appPassword'] as String? ?? '',
      displayName: json['displayName'] as String?,
      lastBoardId: (json['lastBoardId'] as num?)?.toInt(),
      color: json['color'] as String?,
    );
  }
}

/// 界面语言：跟随系统 / 固定英语 / 固定中文。
///
/// 只认中英两种；「跟随系统」时非中文系统一律英语（见 `DeckStrings.resolve`）。
enum DeckLanguage {
  system('system'),
  en('en'),
  zh('zh');

  const DeckLanguage(this.id);

  final String id;

  static DeckLanguage fromId(String? id) => DeckLanguage.values.firstWhere(
        (l) => l.id == id,
        orElse: () => DeckLanguage.system,
      );
}

/// 界面外观：跟随系统 / 固定亮色 / 固定暗色。
enum DeckThemeMode {
  system('system'),
  light('light'),
  dark('dark');

  const DeckThemeMode(this.id);

  final String id;

  static DeckThemeMode fromId(String? id) => DeckThemeMode.values.firstWhere(
        (m) => m.id == id,
        orElse: () => DeckThemeMode.system,
      );
}

/// 强调色：按钮、链接、选中态用的那一支颜色。
///
/// 只换强调色，不动底色的明暗——亮暗由 [DeckThemeMode] 决定，两者互不干扰。
enum DeckAccent {
  blue('blue'),
  teal('teal'),
  green('green'),
  amber('amber'),
  purple('purple'),
  pink('pink');

  const DeckAccent(this.id);

  final String id;

  static DeckAccent fromId(String? id) => DeckAccent.values.firstWhere(
        (a) => a.id == id,
        orElse: () => DeckAccent.blue,
      );
}

/// 列表页（通知、回收站、我的一天、到期……）的内容宽度。
///
/// 定宽是老行为：行被夹到 760 居中，眼睛不用从最左扫到最右。但有人就是在
/// 大屏上看一长串标题，硬夹住反而浪费横向空间，所以交给用户自己选，默认
/// 仍是定宽（对多数人更好读）。
enum DeckContentWidth {
  fixed('fixed'),
  full('full');

  const DeckContentWidth(this.id);

  final String id;

  static DeckContentWidth fromId(String? id) =>
      DeckContentWidth.values.firstWhere(
        (w) => w.id == id,
        orElse: () => DeckContentWidth.fixed,
      );
}

/// 未读提示的样式：数字角标 / 只有红点 / 不提示。
///
/// 红点指应用里的未读标记（侧栏、标题栏那一类），和系统图标的角标分开设置。
enum DeckBadgeStyle {
  number('number'),
  dot('dot'),
  none('none');

  const DeckBadgeStyle(this.id);

  final String id;

  static DeckBadgeStyle fromId(String? id) => DeckBadgeStyle.values.firstWhere(
        (b) => b.id == id,
        orElse: () => DeckBadgeStyle.number,
      );
}

/// 文字大小：跟随系统 / 小 / 标准 / 大 / 特大。
///
/// 「跟随系统」是默认值，直接用系统的字号缩放；其余几档是固定倍率，
/// 用户明确选了就以他的选择为准，不再叠加系统缩放。
enum DeckTextSize {
  system('system', null),
  small('small', 0.88),
  standard('standard', 1),
  large('large', 1.15),
  xlarge('xlarge', 1.32);

  const DeckTextSize(this.id, this.factor);

  final String id;

  /// null 表示跟随系统。
  final double? factor;

  static DeckTextSize fromId(String? id) => DeckTextSize.values.firstWhere(
        (t) => t.id == id,
        orElse: () => DeckTextSize.system,
      );

  /// 在「系统到底会不会给应用一个字号」的前提下，这一档真正生效的值。
  ///
  /// 只有 Android / iOS 有系统字号（fontScale / Dynamic Type）；macOS、Windows、
  /// Linux 都没有：Flutter 桌面端的 textScaler 恒为 1，「跟随系统」选了也不会有
  /// 任何变化。所以在桌面端把它落到「标准」，界面上也不再提供这个选项——一个
  /// 选了没有反应的选项比没有这个选项更糟。
  DeckTextSize resolved({required bool systemScalesText}) =>
      (!systemScalesText && this == DeckTextSize.system)
          ? DeckTextSize.standard
          : this;
}

/// 自动锁屏的空闲时长。
///
/// `never` 不是「不锁」——它只表示「不按空闲时间锁」，启动时与手动「立即锁定」
/// 照旧生效。真想完全不锁，把上面的锁屏总开关关掉。
enum DeckAutoLock {
  never(0),
  min1(1),
  min3(3),
  min5(5),
  min10(10),
  min15(15),
  min30(30);

  const DeckAutoLock(this.minutes);

  /// 0 表示不按空闲时间锁。
  final int minutes;

  static DeckAutoLock fromId(int? minutes) => DeckAutoLock.values.firstWhere(
        (v) => v.minutes == (minutes ?? 5),
        orElse: () => DeckAutoLock.min5,
      );
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// 所有账号 + 当前用哪个。对应官方客户端的「多账号」形态。
class DeckSettings {
  const DeckSettings({
    this.accounts = const [],
    this.activeAccountId,
    this.themeMode = DeckThemeMode.system,
    this.language = DeckLanguage.system,
    this.textSize = DeckTextSize.system,
    this.accent = DeckAccent.blue,
    this.dueReminders = true,
    this.serverNotifications = true,
    this.badgeStyle = DeckBadgeStyle.number,
    this.appIconBadge = true,
    this.sidebarCollapsed = false,
    this.contentWidth = DeckContentWidth.fixed,
    this.calendarSync = false,
    this.calendarId,
    this.logEnabled = true,
    this.logRetentionDays = 7,
    this.logMaxMegabytes = 10,
    this.lockEnabled = false,
    this.lockPasswordHash,
    this.lockBiometric = true,
    this.lockIdle = DeckAutoLock.min5,
  });

  final List<DeckAccount> accounts;
  final String? activeAccountId;

  /// 外观偏好。它是全局的，不属于某个账号。
  final DeckThemeMode themeMode;

  /// 语言偏好。同样是全局的。
  final DeckLanguage language;

  /// 文字大小偏好，默认跟随系统。
  final DeckTextSize textSize;

  /// 强调色偏好，默认 Deck 蓝。
  final DeckAccent accent;

  /// 到期提醒（本地通知）开关。默认开，用户拒绝系统权限时由界面关掉。
  final bool dueReminders;

  /// 服务器通知开关：把 Nextcloud 的 notifications（卡片到期、被指派、
  /// 被评论……）弹成系统通知。没有 notify_push 的实例退回轮询。
  final bool serverNotifications;

  /// 本地日志开关。默认开：出问题时用户手里有东西能发过来。
  final bool logEnabled;

  /// 日志保留多少天（1 / 3 / 7 / 30）。
  final int logRetentionDays;

  /// 日志总量上限（2 / 10 / 50 MB）。
  final int logMaxMegabytes;

  /// 应用内的未读提示样式（侧栏、标题栏上的红点或数字）。
  final DeckBadgeStyle badgeStyle;

  /// 系统图标角标（macOS 是 Dock 上的数字）。默认开，但只在支持的平台生效。
  final bool appIconBadge;

  /// 桌面侧栏是否收起成图标条。窗口偏好，跟账号无关，默认展开。
  final bool sidebarCollapsed;

  /// 列表页内容宽度：定宽（760 居中）/ 全宽。窗口偏好，跟账号无关。
  final DeckContentWidth contentWidth;

  /// 把卡片的到期日单向写进系统日历。默认关：这事要系统日历权限，不能
  /// 装完就伸手要。
  final bool calendarSync;

  /// 写进哪个日历（系统日历的 id）。空 = 用应用自己建的那个。
  final String? calendarId;

  /// 锁屏总开关。默认关：这是「离开座位时别人看不到内容」的功能，
  /// 装完自动锁还要先设密码，会把所有人挡在门外。
  final bool lockEnabled;

  /// 解锁密码的慢哈希（`pbkdf2-sha256$迭代$盐$摘要`，见 `lock_password.dart`）。
  /// 只存哈希不存明文；null 表示还没设密码，此时只允许账号密码强解锁。
  final String? lockPasswordHash;

  /// 允许用系统生物认证（macOS 的 Touch ID、Android 的指纹）解锁。
  /// 只在能力真的存在的平台显示这一项。
  final bool lockBiometric;

  /// 空闲多久自动锁。见 [DeckAutoLock.never]：它不关掉启动锁。
  final DeckAutoLock lockIdle;

  /// 有密码才算「锁得住」。只开了开关没设密码时，界面会引导去设一个。
  bool get hasLockPassword =>
      lockPasswordHash != null && lockPasswordHash!.isNotEmpty;

  bool get hasAccounts => accounts.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeckSettings &&
          activeAccountId == other.activeAccountId &&
          themeMode == other.themeMode &&
          language == other.language &&
          textSize == other.textSize &&
          accent == other.accent &&
          dueReminders == other.dueReminders &&
          serverNotifications == other.serverNotifications &&
          badgeStyle == other.badgeStyle &&
          appIconBadge == other.appIconBadge &&
          sidebarCollapsed == other.sidebarCollapsed &&
          contentWidth == other.contentWidth &&
          calendarSync == other.calendarSync &&
          calendarId == other.calendarId &&
          logEnabled == other.logEnabled &&
          logRetentionDays == other.logRetentionDays &&
          logMaxMegabytes == other.logMaxMegabytes &&
          lockEnabled == other.lockEnabled &&
          lockPasswordHash == other.lockPasswordHash &&
          lockBiometric == other.lockBiometric &&
          lockIdle == other.lockIdle &&
          _listEquals(accounts, other.accounts);

  @override
  int get hashCode => Object.hashAll([
        activeAccountId,
        themeMode,
        language,
        textSize,
        accent,
        dueReminders,
        serverNotifications,
        badgeStyle,
        appIconBadge,
        sidebarCollapsed,
        contentWidth,
        calendarSync,
        calendarId,
        logEnabled,
        logRetentionDays,
        logMaxMegabytes,
        lockEnabled,
        lockPasswordHash,
        lockBiometric,
        lockIdle,
        Object.hashAll(accounts),
      ]);

  /// 当前账号；activeAccountId 失效时退回第一个，避免界面空掉。
  DeckAccount? get active {
    if (accounts.isEmpty) return null;
    for (final a in accounts) {
      if (a.id == activeAccountId) return a;
    }
    return accounts.first;
  }

  DeckSettings copyWith({
    List<DeckAccount>? accounts,
    String? activeAccountId,
    bool clearActiveAccount = false,
    DeckThemeMode? themeMode,
    DeckLanguage? language,
    DeckTextSize? textSize,
    DeckAccent? accent,
    bool? dueReminders,
    bool? serverNotifications,
    DeckBadgeStyle? badgeStyle,
    bool? appIconBadge,
    bool? sidebarCollapsed,
    DeckContentWidth? contentWidth,
    bool? calendarSync,
    String? calendarId,
    bool clearCalendarId = false,
    bool? logEnabled,
    int? logRetentionDays,
    int? logMaxMegabytes,
    bool? lockEnabled,
    String? lockPasswordHash,
    bool clearLockPassword = false,
    bool? lockBiometric,
    DeckAutoLock? lockIdle,
  }) =>
      DeckSettings(
        accounts: accounts ?? this.accounts,
        activeAccountId: clearActiveAccount
            ? null
            : (activeAccountId ?? this.activeAccountId),
        themeMode: themeMode ?? this.themeMode,
        language: language ?? this.language,
        textSize: textSize ?? this.textSize,
        accent: accent ?? this.accent,
        dueReminders: dueReminders ?? this.dueReminders,
        serverNotifications: serverNotifications ?? this.serverNotifications,
        badgeStyle: badgeStyle ?? this.badgeStyle,
        appIconBadge: appIconBadge ?? this.appIconBadge,
        sidebarCollapsed: sidebarCollapsed ?? this.sidebarCollapsed,
        contentWidth: contentWidth ?? this.contentWidth,
        calendarSync: calendarSync ?? this.calendarSync,
        calendarId: clearCalendarId ? null : (calendarId ?? this.calendarId),
        logEnabled: logEnabled ?? this.logEnabled,
        logRetentionDays: logRetentionDays ?? this.logRetentionDays,
        logMaxMegabytes: logMaxMegabytes ?? this.logMaxMegabytes,
        lockEnabled: lockEnabled ?? this.lockEnabled,
        lockPasswordHash: clearLockPassword
            ? null
            : (lockPasswordHash ?? this.lockPasswordHash),
        lockBiometric: lockBiometric ?? this.lockBiometric,
        lockIdle: lockIdle ?? this.lockIdle,
      );

  /// 同 id 则替换，否则追加。
  ///
  /// 基于 [copyWith] 改账号列表，避免手写重建时漏掉后来新增的设置项
  /// （曾经漏掉锁屏密码 / 日历 / 日志，导致每次记住看板都把它们重置成默认）。
  DeckSettings withAccount(DeckAccount account, {bool activate = false}) {
    final next = <DeckAccount>[];
    var replaced = false;
    for (final a in accounts) {
      if (a.id == account.id) {
        next.add(account);
        replaced = true;
      } else {
        next.add(a);
      }
    }
    if (!replaced) next.add(account);
    final targetActive =
        activate ? account.id : (activeAccountId ?? account.id);
    return copyWith(accounts: next, activeAccountId: targetActive);
  }

  DeckSettings withoutAccount(String accountId) {
    final next = accounts.where((a) => a.id != accountId).toList();
    final removedActive = activeAccountId == accountId;
    if (!removedActive) {
      return copyWith(accounts: next);
    }
    if (next.isEmpty) {
      return copyWith(accounts: const [], clearActiveAccount: true);
    }
    return copyWith(accounts: next, activeAccountId: next.first.id);
  }

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
        'accounts': accounts
            .map((a) => a.toJson(includeSecret: includeSecrets))
            .toList(),
        'activeAccountId': activeAccountId,
        'themeMode': themeMode.id,
        'language': language.id,
        'textSize': textSize.id,
        'accent': accent.id,
        'dueReminders': dueReminders,
        'serverNotifications': serverNotifications,
        'badgeStyle': badgeStyle.id,
        'appIconBadge': appIconBadge,
        'sidebarCollapsed': sidebarCollapsed,
        'contentWidth': contentWidth.id,
        'calendarSync': calendarSync,
        if (calendarId != null) 'calendarId': calendarId,
        'logEnabled': logEnabled,
        'logRetentionDays': logRetentionDays,
        'logMaxMegabytes': logMaxMegabytes,
        'lockEnabled': lockEnabled,
        if (lockPasswordHash != null) 'lockPasswordHash': lockPasswordHash,
        'lockBiometric': lockBiometric,
        'lockIdle': lockIdle.minutes,
      };

  factory DeckSettings.fromJson(Map<String, dynamic> json) {
    final raw = json['accounts'];
    final accounts = <DeckAccount>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          accounts.add(DeckAccount.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return DeckSettings(
      accounts: accounts,
      activeAccountId: json['activeAccountId'] as String?,
      themeMode: DeckThemeMode.fromId(json['themeMode'] as String?),
      language: DeckLanguage.fromId(json['language'] as String?),
      textSize: DeckTextSize.fromId(json['textSize'] as String?),
      accent: DeckAccent.fromId(json['accent'] as String?),
      dueReminders: json['dueReminders'] as bool? ?? true,
      serverNotifications: json['serverNotifications'] as bool? ?? true,
      badgeStyle: DeckBadgeStyle.fromId(json['badgeStyle'] as String?),
      appIconBadge: json['appIconBadge'] as bool? ?? true,
      sidebarCollapsed: json['sidebarCollapsed'] as bool? ?? false,
      contentWidth: DeckContentWidth.fromId(json['contentWidth'] as String?),
      calendarSync: json['calendarSync'] as bool? ?? false,
      calendarId: json['calendarId'] as String?,
      logEnabled: json['logEnabled'] as bool? ?? true,
      logRetentionDays: (json['logRetentionDays'] as num?)?.toInt() ?? 7,
      logMaxMegabytes: (json['logMaxMegabytes'] as num?)?.toInt() ?? 10,
      lockEnabled: json['lockEnabled'] as bool? ?? false,
      lockPasswordHash: json['lockPasswordHash'] as String?,
      lockBiometric: json['lockBiometric'] as bool? ?? true,
      lockIdle: DeckAutoLock.fromId((json['lockIdle'] as num?)?.toInt()),
    );
  }
}

/// 账号配置的读写。
///
/// 应用密码**随配置一起存**（macOS 在 `~/Library/Preferences` 的 plist 里，
/// 文件权限跟随用户账户）。早期版本把密码放进系统钥匙串，但自签构建每次
/// 启动都要用户点一次授权，实际体验比明文存储更糟，而且大多数应用也是
/// 这么存登录态——所以现在登录一次就不再打扰。
///
/// 老用户的密码仍留在钥匙串里，由数据迁移（版本 4）搬回来并删掉旧条目。
class ConfigStore {
  ConfigStore({Future<SharedPreferences>? prefs})
      : _prefsFuture = prefs ?? SharedPreferences.getInstance();

  static const _key = 'nc_deck_settings_v3';

  /// 单账号时代的键，只用于一次性迁移。
  static const _legacyKey = 'nc_deck_config_v2';

  final Future<SharedPreferences> _prefsFuture;

  /// 钥匙串里每条密码的键名，数据迁移用它把老密码搬回配置。
  static String secretKeyFor(String accountId) => 'deck.appPassword.$accountId';

  Future<DeckSettings> load() async {
    final prefs = await _prefsFuture;
    final raw = prefs.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      DeckSettings? stored;
      try {
        stored = DeckSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        // 坏了就当没配过，下面继续尝试迁移。
      }
      if (stored != null) return stored;
    }
    return _migrateLegacy(prefs);
  }

  /// 老版本只存了一个连接，这里搬到 accounts[0]，用户不用重新登录。
  Future<DeckSettings> _migrateLegacy(SharedPreferences prefs) async {
    final raw = prefs.getString(_legacyKey);
    if (raw == null || raw.isEmpty) return const DeckSettings();
    DeckAccount? account;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final baseUrl = json['baseUrl'] as String? ?? '';
      final username = json['username'] as String? ?? '';
      final appPassword = json['appPassword'] as String? ?? '';
      if (baseUrl.isNotEmpty && username.isNotEmpty && appPassword.isNotEmpty) {
        account = DeckAccount(
          id: DeckAccount.makeId(baseUrl, username),
          baseUrl: baseUrl,
          username: username,
          appPassword: appPassword,
          lastBoardId: (json['lastBoardId'] as num?)?.toInt(),
        );
      }
    } catch (_) {
      return const DeckSettings();
    }
    if (account == null) return const DeckSettings();
    final settings = DeckSettings(
      accounts: [account],
      activeAccountId: account.id,
    );
    await save(settings);
    await prefs.remove(_legacyKey);
    return settings;
  }

  Future<void> save(DeckSettings settings) async {
    final prefs = await _prefsFuture;
    await prefs.setString(_key, jsonEncode(settings.toJson()));
  }

  Future<void> clear() async {
    final prefs = await _prefsFuture;
    await prefs.remove(_key);
  }
}
