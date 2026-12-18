// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/deck_strings.dart';
import 'secret_store.dart';

/// 一个已登录的 Nextcloud 账号。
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
  });

  /// 服务器 + 用户名的稳定标识，用于持久化里定位某个账号。
  static String makeId(String baseUrl, String username) =>
      '${baseUrl.toLowerCase()}|${username.toLowerCase()}';

  final String id;
  final String baseUrl;
  final String username;
  final String appPassword;

  /// Nextcloud 里的显示名（`displayname`），取不到就退回用户名。
  final String? displayName;

  /// 该账号上次打开的看板，只用来恢复现场，不是「唯一看板」这种业务假设。
  final int? lastBoardId;

  bool get hasCredentials =>
      baseUrl.trim().isNotEmpty &&
      username.trim().isNotEmpty &&
      appPassword.isNotEmpty;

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
          lastBoardId == other.lastBoardId;

  @override
  int get hashCode => Object.hash(
        id,
        baseUrl,
        username,
        appPassword,
        displayName,
        lastBoardId,
      );

  DeckAccount copyWith({
    String? baseUrl,
    String? username,
    String? appPassword,
    String? displayName,
    int? lastBoardId,
    bool clearLastBoard = false,
    bool clearDisplayName = false,
  }) {
    return DeckAccount(
      id: id,
      baseUrl: baseUrl ?? this.baseUrl,
      username: username ?? this.username,
      appPassword: appPassword ?? this.appPassword,
      displayName: clearDisplayName ? null : (displayName ?? this.displayName),
      lastBoardId: clearLastBoard ? null : (lastBoardId ?? this.lastBoardId),
    );
  }

  Map<String, dynamic> toJson({bool includeSecret = true}) => {
        'id': id,
        'baseUrl': baseUrl,
        'username': username,
        if (includeSecret) 'appPassword': appPassword,
        'displayName': displayName,
        'lastBoardId': lastBoardId,
      };

  factory DeckAccount.fromJson(Map<String, dynamic> json) {
    final baseUrl = json['baseUrl'] as String? ?? '';
    final username = json['username'] as String? ?? '';
    return DeckAccount(
      id: json['id'] as String? ?? DeckAccount.makeId(baseUrl, username),
      baseUrl: baseUrl,
      username: username,
      appPassword: json['appPassword'] as String? ?? '',
      displayName: json['displayName'] as String?,
      lastBoardId: (json['lastBoardId'] as num?)?.toInt(),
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
  });

  final List<DeckAccount> accounts;
  final String? activeAccountId;

  /// 外观偏好。它是全局的，不属于某个账号。
  final DeckThemeMode themeMode;

  /// 语言偏好。同样是全局的。
  final DeckLanguage language;

  bool get hasAccounts => accounts.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeckSettings &&
          activeAccountId == other.activeAccountId &&
          themeMode == other.themeMode &&
          language == other.language &&
          _listEquals(accounts, other.accounts);

  @override
  int get hashCode => Object.hash(
      activeAccountId, themeMode, language, Object.hashAll(accounts));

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
    DeckThemeMode? themeMode,
    DeckLanguage? language,
  }) =>
      DeckSettings(
        accounts: accounts ?? this.accounts,
        activeAccountId: activeAccountId ?? this.activeAccountId,
        themeMode: themeMode ?? this.themeMode,
        language: language ?? this.language,
      );

  /// 同 id 则替换，否则追加。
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
    return DeckSettings(
      accounts: next,
      activeAccountId: activate ? account.id : (activeAccountId ?? account.id),
      themeMode: themeMode,
      language: language,
    );
  }

  DeckSettings withoutAccount(String accountId) {
    final next = accounts.where((a) => a.id != accountId).toList();
    var active = activeAccountId;
    if (active == accountId) {
      active = next.isEmpty ? null : next.first.id;
    }
    return DeckSettings(
      accounts: next,
      activeAccountId: active,
      themeMode: themeMode,
      language: language,
    );
  }

  Map<String, dynamic> toJson({bool includeSecrets = true}) => {
        'accounts': accounts
            .map((a) => a.toJson(includeSecret: includeSecrets))
            .toList(),
        'activeAccountId': activeAccountId,
        'themeMode': themeMode.id,
        'language': language.id,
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
    );
  }
}

/// 账号配置的读写。
///
/// 应用密码**不再写进 plist / NSUserDefaults**：密码进系统钥匙串（macOS
/// 是 Keychain），plist 里只留服务器地址、用户名、显示名、上次看板这些
/// 不敏感的东西。只有钥匙串真的不可用时才退回明文，并通过 [secretsSecure]
/// 把这件事暴露给界面提示。
class ConfigStore {
  ConfigStore({SecretStore? secrets, Future<SharedPreferences>? prefs})
      : _secrets = secrets ?? KeychainSecretStore(),
        _prefsFuture = prefs ?? SharedPreferences.getInstance();

  static const _key = 'nc_deck_settings_v3';

  /// 单账号时代的键，只用于一次性迁移。
  static const _legacyKey = 'nc_deck_config_v2';

  final SecretStore _secrets;
  final Future<SharedPreferences> _prefsFuture;

  /// 最近一次落盘时，密码是否真的进了系统安全存储。
  bool _secretsSecure = true;
  bool get secretsSecure => _secretsSecure;

  /// 钥匙串不可用时的具体原因（界面上给用户看的一句话）。
  String? _secretsError;
  String? get secretsError => _secretsError;

  /// 钥匙串里每条密码的键名，带上账号 id 以免多账号互相覆盖。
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
      if (stored != null) return _hydrate(stored);
    }
    return _migrateLegacy(prefs);
  }

  /// 把钥匙串里的密码补回账号对象；顺便把历史上留在 plist 里的明文搬走。
  Future<DeckSettings> _hydrate(DeckSettings settings) async {
    final accounts = <DeckAccount>[];
    var migrated = false;
    var allSecure = true;
    for (final account in settings.accounts) {
      String? secret;
      try {
        secret = await _secrets.read(secretKeyFor(account.id));
      } catch (e) {
        allSecure = false;
        _secretsError = _describe(e);
      }
      if (secret != null && secret.isNotEmpty) {
        accounts.add(account.copyWith(appPassword: secret));
        if (account.appPassword.isNotEmpty) migrated = true;
        continue;
      }
      if (account.appPassword.isEmpty) {
        accounts.add(account);
        continue;
      }
      // 老版本留在 plist 里的明文：搬到钥匙串，然后重写配置去掉它。
      try {
        await _secrets.write(secretKeyFor(account.id), account.appPassword);
        migrated = true;
        accounts.add(account);
      } catch (e) {
        allSecure = false;
        _secretsError = _describe(e);
        accounts.add(account);
      }
    }
    _secretsSecure = allSecure;
    // 只换账号列表，其余偏好（外观等）必须原样带走，否则每次读配置都会把它们重置。
    final hydrated = settings.copyWith(accounts: accounts);
    if (migrated || !allSecure) {
      // migrated=true 且钥匙串可用时，写回去的就是不带密码的版本。
      await save(hydrated);
    }
    return hydrated;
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
    var allSecure = true;
    for (final account in settings.accounts) {
      if (account.appPassword.isEmpty) continue;
      try {
        await _secrets.write(secretKeyFor(account.id), account.appPassword);
      } catch (e) {
        allSecure = false;
        _secretsError = _describe(e);
      }
    }
    _secretsSecure = allSecure;
    final prefs = await _prefsFuture;
    // 钥匙串可用时不写密码；不可用才退回明文，保证还能登录。
    await prefs.setString(
      _key,
      jsonEncode(settings.toJson(includeSecrets: !allSecure)),
    );
  }

  /// 把 PlatformException 的原始信息压成一句人话。
  String _describe(Object e) {
    final text = '$e';
    if (text.contains('-34018')) {
      return DeckStrings.current.keychainUnavailable;
    }
    return text;
  }

  /// 移除某个账号时把它的钥匙串条目也删掉。
  Future<void> forgetAccount(String accountId) async {
    try {
      await _secrets.delete(secretKeyFor(accountId));
    } catch (_) {
      // 删不掉不影响主流程，最多留一条无主密码。
    }
  }

  Future<void> clear() async {
    final settings = await load();
    for (final account in settings.accounts) {
      await forgetAccount(account.id);
    }
    final prefs = await _prefsFuture;
    await prefs.remove(_key);
  }
}
