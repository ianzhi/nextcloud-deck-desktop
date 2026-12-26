// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/di/deck_kernel.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/core/login_flow.dart';
import 'package:flutter_nc_deck/src/core/system_shell.dart';

class AccountActions {
  AccountActions(this._ref);

  final Ref _ref;

  Future<DeckSettings> _load() => _ref.read(configStoreProvider).load();

  static DeckAccount? _find(List<DeckAccount> accounts, String id) {
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }

  Future<void> _save(DeckSettings settings) async {
    await _ref.read(configStoreProvider).save(settings);
    _ref.invalidate(settingsProvider);
    await _ref.read(settingsProvider.future);
  }

  /// 登录成功（Login Flow 或手动填）后落库。同服务器同用户则覆盖旧凭证。
  Future<DeckAccount> addAccount({
    required String baseUrl,
    required String username,
    required String appPassword,
    String? displayName,
  }) async {
    final account = DeckAccount(
      id: DeckAccount.makeId(baseUrl, username),
      baseUrl: baseUrl,
      username: username,
      appPassword: appPassword,
      displayName: displayName,
    );
    final settings = await _load();
    await _save(settings.withAccount(account, activate: true));
    _resetBoardSelection();
    // 显示名取不到也无所谓，别挡住登录。
    unawaited(_refreshDisplayName(account.id));
    return account;
  }

  /// 从 Login Flow 的结果直接建账号。
  Future<DeckAccount> addFromLogin(LoginFlowCredentials creds) => addAccount(
        baseUrl: DeckClient.normalizeBaseUrl(creds.serverUrl),
        username: creds.loginName,
        appPassword: creds.appPassword,
      );

  Future<void> switchAccount(String accountId) async {
    final settings = await _load();
    if (settings.active?.id == accountId) return;
    await _save(settings.copyWith(activeAccountId: accountId));
    _ref.read(panelViewProvider.notifier).state = PanelView.board;
    _ref.read(panelErrorProvider.notifier).state = null;
    _resetBoardSelection();
    unawaited(_ref.read(syncControllerProvider.notifier).reload());
  }

  Future<void> removeAccount(String accountId) async {
    final settings = await _load();
    await _save(settings.withoutAccount(accountId));
    // 账号已从配置里摘掉；再把本地缓存副本清掉，磁盘上不留它的东西。
    final stores =
        _ref.read(appKernelProvider).services.get<LocalStoreFactory>();
    unawaited(stores.forAccount(accountId).wipe());
    stores.forget(accountId);
    _resetBoardSelection();
    unawaited(_ref.read(syncControllerProvider.notifier).reload());
    if (!(await _load()).hasAccounts) {
      _ref.read(panelViewProvider.notifier).state = PanelView.settings;
    }
  }

  /// 账号密码变了（重新登录同一账号）时覆盖。
  Future<void> updateCredentials(
    String accountId, {
    required String baseUrl,
    required String username,
    required String appPassword,
  }) async {
    final settings = await _load();
    final old = _find(settings.accounts, accountId);
    if (old == null) {
      await addAccount(
          baseUrl: baseUrl, username: username, appPassword: appPassword);
      return;
    }
    await _save(settings.withAccount(old.copyWith(
      baseUrl: baseUrl,
      username: username,
      appPassword: appPassword,
    )));
  }

  Future<void> renameDisplayName(String accountId, String displayName) async {
    final settings = await _load();
    final old = _find(settings.accounts, accountId);
    if (old == null) return;
    await _save(settings.withAccount(old.copyWith(displayName: displayName)));
  }

  /// 外观偏好（跟随系统 / 亮色 / 暗色）。全局生效，跟账号无关。
  Future<void> setThemeMode(DeckThemeMode mode) async {
    final settings = await _load();
    if (settings.themeMode == mode) return;
    await _save(settings.copyWith(themeMode: mode));
  }

  /// 语言偏好（跟随系统 / 英语 / 中文）。全局生效，跟账号无关。
  Future<void> setLanguage(DeckLanguage language) async {
    final settings = await _load();
    if (settings.language == language) return;
    await _save(settings.copyWith(language: language));
  }

  /// 文字大小（跟随系统 / 小 / 标准 / 大 / 特大）。全局生效。
  Future<void> setTextSize(DeckTextSize size) async {
    final settings = await _load();
    if (settings.textSize == size) return;
    await _save(settings.copyWith(textSize: size));
  }

  /// 强调色（主题色）。和亮暗一样是全局偏好，切换后整棵树重建。
  Future<void> setAccent(DeckAccent accent) async {
    final settings = await _load();
    if (settings.accent == accent) return;
    await _save(settings.copyWith(accent: accent));
  }

  /// 到期提醒开关。打开时顺便申请通知权限并立刻重排一次。
  Future<bool> setDueReminders(bool enabled) async {
    final settings = await _load();
    if (settings.dueReminders == enabled) return true;
    await _save(settings.copyWith(dueReminders: enabled));
    final scheduler = _ref.read(reminderSchedulerProvider);
    if (!enabled) {
      await scheduler?.cancelAll();
      return true;
    }
    final granted = await scheduler?.requestPermission() ?? false;
    if (!granted) {
      await _save(settings.copyWith(dueReminders: false));
      return false;
    }
    await _ref.read(dueReminderServiceProvider).sync();
    return true;
  }

  /// 服务器通知开关。打开时申请权限并立刻起一次同步；拒绝就回滚成关。
  Future<bool> setServerNotifications(bool enabled) async {
    final settings = await _load();
    if (settings.serverNotifications == enabled) return true;
    await _save(settings.copyWith(serverNotifications: enabled));
    final scheduler = _ref.read(reminderSchedulerProvider);
    if (enabled) {
      final granted = await scheduler?.requestPermission() ?? false;
      if (!granted) {
        await _save(settings.copyWith(serverNotifications: false));
        return false;
      }
    }
    await _ref.read(serverNotificationServiceProvider).restart();
    return true;
  }

  /// 系统日历同步开关。打开时申请日历权限、建日历并回填一次；拒绝就保持关。
  Future<bool> setCalendarSync(bool enabled) async {
    final calendar = _ref.read(calendarSyncProvider);
    if (!enabled) {
      await calendar.disable();
      return true;
    }
    return calendar.enable();
  }

  /// 换写入哪个系统日历（系统日历的 id）。
  Future<void> setCalendarTarget(String calendarId) =>
      _ref.read(calendarSyncProvider).setCalendar(calendarId);

  /// 应用内未读提示的样式：数字角标 / 红点 / 不提示。
  Future<void> setBadgeStyle(DeckBadgeStyle style) async {
    final settings = await _load();
    if (settings.badgeStyle == style) return;
    await _save(settings.copyWith(badgeStyle: style));
  }

  /// 系统图标角标开关。关掉立刻把角标清掉，别让 Dock 上留个旧数字。
  /// 列表页内容宽度：定宽 / 全宽。纯窗口偏好，不触发同步。
  Future<void> setContentWidth(DeckContentWidth width) async {
    final settings = await _load();
    if (settings.contentWidth == width) return;
    await _save(settings.copyWith(contentWidth: width));
  }

  /// 桌面侧栏收起/展开。纯窗口偏好，不触发同步、不影响账号。
  Future<void> setSidebarCollapsed(bool collapsed) async {
    final settings = await _load();
    if (settings.sidebarCollapsed == collapsed) return;
    await _save(settings.copyWith(sidebarCollapsed: collapsed));
  }

  Future<void> setAppIconBadge(bool enabled) async {
    final settings = await _load();
    if (settings.appIconBadge == enabled) return;
    await _save(settings.copyWith(appIconBadge: enabled));
    if (!enabled) await SystemShell.instance.setAppIconBadge(0);
  }

  /// 日志总开关。关掉立刻停写，已有日志保留（用户要清另点清理）。
  Future<void> setLogEnabled(bool enabled) async {
    final settings = await _load();
    if (settings.logEnabled == enabled) return;
    await _save(settings.copyWith(logEnabled: enabled));
  }

  /// 日志保留跨度（天）。1 / 3 / 7 / 30。
  Future<void> setLogRetentionDays(int days) async {
    final settings = await _load();
    if (settings.logRetentionDays == days) return;
    await _save(settings.copyWith(logRetentionDays: days));
  }

  /// 日志总量上限（MB）。2 / 10 / 50。
  Future<void> setLogMaxMegabytes(int megabytes) async {
    final settings = await _load();
    if (settings.logMaxMegabytes == megabytes) return;
    await _save(settings.copyWith(logMaxMegabytes: megabytes));
  }

  /// 记下这个账号最后看的看板，下次切换回来直接回到同一块。
  Future<void> rememberBoard(String accountId, int? boardId) async {
    final settings = await _load();
    final old = _find(settings.accounts, accountId);
    if (old == null) return;
    await _save(settings.withAccount(
      boardId == null
          ? old.copyWith(clearLastBoard: true)
          : old.copyWith(lastBoardId: boardId),
    ));
  }

  Future<void> _refreshDisplayName(String accountId) async {
    final settings = await _load();
    final account = _find(settings.accounts, accountId);
    if (account == null || !account.hasCredentials) return;
    if (account.displayName != null && account.displayName!.isNotEmpty) return;
    final client = _ref
        .read(appKernelProvider)
        .services
        .get<DeckClientFactory>()
        .create(account);
    final name = await client.fetchDisplayName();
    if (name != null) await renameDisplayName(accountId, name);
  }

  void _resetBoardSelection() {
    _ref.read(selectedBoardIdProvider.notifier).state = null;
    _ref.invalidate(boardsProvider);
    _ref.invalidate(boardProvider);
  }
}
