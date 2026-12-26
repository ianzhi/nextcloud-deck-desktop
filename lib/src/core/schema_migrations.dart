// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/secret_store.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// # 本地数据版本与迁移
///
/// 客户端的本地数据分三层，每一层都有各自的兼容策略：
///
/// | 层 | 位置 | 内容 | 坏了会怎样 |
/// | --- | --- | --- | --- |
/// | 配置 | SharedPreferences（macOS 是 `~/Library/Preferences/com.ianzhi.flutterNcDeck.plist`） | 账号列表、当前账号、主题、窗口尺寸 | 账号丢失 = 用户要重新登录，必须迁移 |
/// | 密钥 | 曾用系统钥匙串 `deck.appPassword.<accountId>` | 应用密码 | v4 起改随配置保存，旧条目在迁移时删除 |
/// | 缓存 | `<Application Support>/deck-cache/<account>/cache.db`（SQLite） | 看板、卡片、评论副本 + 离线操作队列 | 看板副本可以丢弃重建，**离线队列不能** |
///
/// 版本号存在 `nc_deck_data_version`。每次启动先跑本文件的迁移链，再让配置层
/// 读数据——顺序不能反，否则读到的是旧格式。
///
/// **加新迁移的规矩**
/// 1. 版本号只加不减，[deckDataVersion] 加一；
/// 2. 新步骤写在 `_steps` 末尾，函数只处理「上一步到这一步」的那段数据；
/// 3. 步骤必须幂等：中途崩溃后重跑不能把数据改坏；
/// 4. 破坏性动作（删缓存、清队列）只允许针对「可以重建」的数据；
/// 5. 数据库里的版本比当前应用新时，一律不动数据，交给界面提示用户升级。
const int deckDataVersion = 5;

/// SharedPreferences 里的版本键。注意 macOS 上实际落盘的键名会被
/// shared_preferences 加上 `flutter.` 前缀，代码里只写这一个名字。
const String deckDataVersionKey = 'nc_deck_data_version';

/// 缓存格式版本，写在 `deck-cache/meta.json`；没有这个文件的老缓存直接重建。
/// 格式 2 是 JSON 文件时代，格式 3 起看板/评论/队列都在 `cache.db` 里。
const int deckCacheFormat = 3;

/// 一次迁移跑完的结果。
class DataMigrationReport {
  const DataMigrationReport({
    required this.from,
    required this.to,
    this.applied = const [],
    this.warnings = const [],
    this.tooNew = false,
  });

  final int from;
  final int to;

  /// 本次真正执行的步骤名，方便在日志里看「这次升级改了什么」。
  final List<String> applied;

  /// 没做成功但不致命的事，界面上会提示一句。
  final List<String> warnings;

  /// 本地数据来自更高版本的应用，本次什么都没动。
  final bool tooNew;

  bool get changed => applied.isNotEmpty;
}

/// 一个迁移步骤：从 [from] 版本的数据变成 [from] + 1。
class _Step {
  const _Step(this.from, this.label, this.run);

  final int from;
  final String label;
  final Future<void> Function(_Context ctx) run;
}

class _Context {
  _Context({
    required this.prefs,
    required this.secrets,
    required this.supportDir,
    required this.warnings,
  });

  final SharedPreferences prefs;
  final SecretStore secrets;
  final Directory? supportDir;
  final List<String> warnings;

  Directory? get cacheRoot =>
      supportDir == null ? null : Directory('${supportDir!.path}/deck-cache');
}

Future<DataMigrationReport> runDataMigrations({
  SharedPreferences? prefs,
  SecretStore? secrets,
  Directory? supportDir,
}) async {
  final store = prefs ?? await SharedPreferences.getInstance();
  final from = store.getInt(deckDataVersionKey) ?? 0;
  if (from > deckDataVersion) {
    return DataMigrationReport(
      from: from,
      to: from,
      tooNew: true,
      warnings: [
        DeckStrings.current.dataTooNew('$from', deckDataVersion),
      ],
    );
  }
  if (from == deckDataVersion) {
    return DataMigrationReport(from: from, to: from);
  }

  final dir = supportDir ?? await _defaultSupportDir();
  final warnings = <String>[];
  final ctx = _Context(
    prefs: store,
    secrets: secrets ?? KeychainSecretStore(),
    supportDir: dir,
    warnings: warnings,
  );

  final applied = <String>[];
  var current = from;
  for (final step in _steps) {
    if (step.from != current) continue;
    try {
      await step.run(ctx);
      current = step.from + 1;
      await store.setInt(deckDataVersionKey, current);
      applied.add(step.label);
    } catch (e) {
      // 这一步没做完就停下：版本号停在原处，下次启动重跑这一条。
      warnings.add('${step.label}：$e');
      break;
    }
  }

  return DataMigrationReport(
    from: from,
    to: current,
    applied: applied,
    warnings: warnings,
  );
}

Future<Directory?> _defaultSupportDir() async {
  try {
    return await getApplicationSupportDirectory();
  } catch (_) {
    return null;
  }
}

final List<_Step> _steps = [
  _Step(0, '统一账号配置键', (ctx) async {
    // 0.1.0 之前只存一个连接（nc_deck_config_v1 / v2），现在存账号列表。
    final existing = ctx.prefs.getString('nc_deck_settings_v3');
    if (existing != null && existing.trim().isNotEmpty) {
      // 已经写过 v3 配置，只需把老键清掉。
      await ctx.prefs.remove('nc_deck_config_v1');
      await ctx.prefs.remove('nc_deck_config_v2');
      return;
    }
    for (final key in const ['nc_deck_config_v2', 'nc_deck_config_v1']) {
      final raw = ctx.prefs.getString(key);
      if (raw == null || raw.trim().isEmpty) continue;
      try {
        final json = jsonDecode(raw) as Map<String, dynamic>;
        final baseUrl = (json['baseUrl'] as String? ?? '').trim();
        final username = (json['username'] as String? ?? '').trim();
        final password = json['appPassword'] as String? ?? '';
        if (baseUrl.isEmpty || username.isEmpty) continue;
        final account = DeckAccount(
          id: DeckAccount.makeId(baseUrl, username),
          baseUrl: baseUrl,
          username: username,
          appPassword: password,
          lastBoardId: (json['lastBoardId'] as num?)?.toInt(),
        );
        final settings = DeckSettings(
          accounts: [account],
          activeAccountId: account.id,
        );
        await ctx.prefs.setString(
          'nc_deck_settings_v3',
          jsonEncode(settings.toJson()),
        );
        await ctx.prefs.remove('nc_deck_config_v1');
        await ctx.prefs.remove('nc_deck_config_v2');
        return;
      } catch (_) {
        // 这一份读不动就试下一份，最后什么也没有就等于新装。
      }
    }
  }),
  // 历史步骤：当时把密码写进钥匙串。现在密码随配置保存（见版本 4），
  // 新装用户不需要再碰钥匙串，所以这里保持空实现，只占住版本号。
  _Step(1, '应用密码迁入钥匙串（已废弃）', (ctx) async {}),

  _Step(2, '重建旧缓存并写入格式标记', (ctx) async {
    final root = ctx.cacheRoot;
    if (root == null || !await root.exists()) return;
    final meta = File('${root.path}/meta.json');
    var format = 0;
    if (await meta.exists()) {
      try {
        final json = jsonDecode(await meta.readAsString());
        if (json is Map && json['format'] is num) {
          format = (json['format'] as num).toInt();
        }
      } catch (_) {
        // 标记文件坏了当作没有。
      }
    }
    // 老缓存（没有格式标记 / 格式太老）整体丢弃：它只是服务器数据的副本，
    // 重建一次就是一次正常的同步，比在旧结构上写兼容代码可靠得多。
    //
    // 例外是离线操作队列——那是用户还没发出去的真实改动，不是副本，
    // 重建前先按账号目录搬过去。
    if (format < deckCacheFormat) {
      await root.create(recursive: true);
      await for (final entry in root.list()) {
        if (entry is! Directory) continue;
        List<dynamic> pending = const [];
        final queue = File('${entry.path}/queue.json');
        if (await queue.exists()) {
          try {
            final json = jsonDecode(await queue.readAsString());
            final ops = json is Map ? json['ops'] : null;
            if (ops is List && ops.isNotEmpty) pending = ops;
          } catch (_) {
            // 队列本身坏了，那也没办法救
          }
        }
        try {
          await entry.delete(recursive: true);
          if (pending.isNotEmpty) {
            await Directory(entry.path).create(recursive: true);
            await File('${entry.path}/queue.json')
                .writeAsString(jsonEncode({'ops': pending}));
          }
        } catch (e) {
          ctx.warnings.add('清理旧缓存失败：$e');
        }
      }
    }
    await root.create(recursive: true);
    await meta.writeAsString(jsonEncode({
      'format': deckCacheFormat,
      'app': appVersion,
      'updatedAt': DateTime.now().toIso8601String(),
    }));
  }),
  _Step(3, '应用密码从钥匙串搬回配置', (ctx) async {
    // v3 及更早：密码存在系统钥匙串里，配置里的 appPassword 是空串。
    // 自签构建每次启动都要用户授权一次，体验太差；从 v4 起密码随配置保存。
    final raw = ctx.prefs.getString('nc_deck_settings_v3');
    if (raw == null || raw.trim().isEmpty) return;
    final settings = DeckSettings.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
    var changed = false;
    final kept = <DeckAccount>[];
    for (final account in settings.accounts) {
      if (account.appPassword.isNotEmpty) {
        kept.add(account);
        continue;
      }
      String? secret;
      try {
        secret = await ctx.secrets.read(ConfigStore.secretKeyFor(account.id));
      } catch (e) {
        // 用户拒绝授权 / 钥匙串坏了：不阻塞启动，下次登录时重新输入密码。
        ctx.warnings.add(
          '${DeckStrings.current.keychainUnavailable}：$e',
        );
      }
      if (secret != null && secret.isNotEmpty) {
        kept.add(account.copyWith(appPassword: secret));
        changed = true;
        continue;
      }
      kept.add(account);
    }
    if (changed) {
      await ctx.prefs.setString(
        'nc_deck_settings_v3',
        jsonEncode(
          DeckSettings(
            accounts: kept,
            activeAccountId: settings.activeAccountId,
            themeMode: settings.themeMode,
            language: settings.language,
            // 迁移只搬密码，其余偏好原样带过去，别让升级顺手改设置。
            textSize: settings.textSize,
            accent: settings.accent,
            dueReminders: settings.dueReminders,
            serverNotifications: settings.serverNotifications,
            badgeStyle: settings.badgeStyle,
            appIconBadge: settings.appIconBadge,
          ).toJson(),
        ),
      );
    }
    // 配置里已经有密码了，钥匙串里的旧条目没用了，删掉免得继续弹授权。
    // 即使这次没搬东西（升级前就是明文）也要清，否则系统仍会为旧条目弹窗。
    for (final account in (changed ? kept : settings.accounts)) {
      if (account.appPassword.isEmpty) continue;
      try {
        await ctx.secrets.delete(ConfigStore.secretKeyFor(account.id));
      } catch (_) {
        // 删不掉最多留一条无主条目，不影响使用。
      }
    }
  }),

  _Step(4, '缓存从 JSON 文件搬进 SQLite', (ctx) async {
    // v4 及更早：看板、评论、队列都是 `<account>/` 下的 JSON 文件。
    // v5 起统一进同目录的 cache.db（一个事务写缓存 + 队列）。
    final root = ctx.cacheRoot;
    if (root == null || !await root.exists()) return;
    await for (final entry in root.list()) {
      if (entry is! Directory) continue;
      try {
        final warnings = await importLegacyJsonCache(entry);
        ctx.warnings.addAll(warnings);
      } catch (e) {
        // 单个账号目录坏了不影响别的账号；旧文件原样留着，下次启动重试。
        ctx.warnings.add('缓存迁移失败（${entry.path}）：$e');
      }
    }
  }),
];
