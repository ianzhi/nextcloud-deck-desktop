// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/lock_password.dart';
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
    await _afterAccountChanged();
    // 显示名取不到也无所谓，别挡住登录。
    unawaited(_refreshDisplayName(account.id));
    return account;
  }

  /// 从 Login Flow 的结果直接建账号。
  Future<DeckAccount> addFromLogin(LoginFlowCredentials creds) => addAccount(
        baseUrl: DeckClientBase.normalizeBaseUrl(creds.serverUrl),
        username: creds.loginName,
        appPassword: creds.appPassword,
      );

  /// 新建并切换到一个纯本地空间。
  ///
  /// 本地空间不联网、没有凭据，数据落在按 id 隔离的独立缓存库；id 带时间戳
  /// 与随机段，避免同一微秒连建两个空间时撞目录。
  Future<DeckAccount> createLocalSpace({
    required String name,
    String? color,
  }) async {
    final unique =
        '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(0xffff).toRadixString(16)}';
    final account = DeckAccount.local(
      id: DeckAccount.localIdOf(unique),
      name: name.trim(),
      color: color,
    );
    final settings = await _load();
    await _save(settings.withAccount(account, activate: true));
    await _afterAccountChanged();
    return account;
  }

  /// 改本地空间的标识色（服务器账号暂不支持）。
  Future<void> setLocalSpaceColor(String accountId, String color) async {
    final settings = await _load();
    final old = _find(settings.accounts, accountId);
    if (old == null || !old.isLocal || old.color == color) return;
    await _save(settings.withAccount(old.copyWith(color: color)));
  }

  Future<void> switchAccount(String accountId) async {
    final settings = await _load();
    if (settings.active?.id == accountId) return;
    await _save(settings.copyWith(activeAccountId: accountId));
    await _afterAccountChanged();
  }

  /// 当前账号换了（切账号、登录新账号、换凭证）之后要跟着换的东西，只在这里做。
  ///
  /// 以前这些事散在几处隐式兜底里：通知靠 AppShell 监听 settings 重生、提醒靠
  /// 看板列表变化间接触发、日历只等回前台。结果是「谁在什么时候被重建」取决于
  /// 哪个 widget 正好在跑，读代码读不出来。现在统一成一个显式序列，顺序也有
  /// 讲究：先切界面状态（快），再让同步拿新账号的队列（读写都靠它），最后才是
  /// 后台的推送、提醒、日历（都可失败、都只影响附加能力）。
  Future<void> _afterAccountChanged() async {
    // 换人就得重新验一次身份：上一个人的解锁状态不能顺延给下一个账号。
    // 放在最前面——先把界面挡住，再去做后面那些耗时的重建。
    unawaited(_ref.read(lockControllerProvider.notifier).lockForAccountChange());
    _ref.read(panelViewProvider.notifier).state = PanelView.board;
    _ref.read(panelErrorProvider.notifier).state = null;
    _resetBoardSelection();
    // 凭证失效的标记按账号记，切过来自动失效；显式清一次免得切回坏账号时
    // 还惦记着上一次的提示。
    _ref.read(authInvalidAccountProvider.notifier).clear();

    // 切账号不主动关旧库：旧账号可能还有一次 writeBoard / enqueue 在跑，关掉
    // 会把那次本地写弄丢（尤其是离线写入）。旧库留着只是多一条连接，退出应用
    // 或删账号时（factory.forget / forgetAll）会关掉。
    final sync = _ref.read(syncControllerProvider.notifier);
    unawaited(sync.reload());

    // 到期提醒只依赖本地看板数据，本地空间同样可用；服务器推送通道与系统日历
    // 同步必须有凭据，本地空间直接跳过，免得每次切过来都做一轮必败的请求。
    unawaited(_refreshDueReminders());
    final isLocal = _ref.read(activeAccountProvider)?.isLocal ?? false;
    if (!isLocal) {
      unawaited(_restartNotificationChannel());
      unawaited(_pullCalendar());
    }
  }

  /// 通知长连接按新账号重建（开关关着时 restart 自己会停掉旧的）。
  Future<void> _restartNotificationChannel() async {
    try {
      await _ref.read(serverNotificationServiceProvider).restart();
    } catch (_) {
      // 没有通知权限、服务器没有 notify_push 都算正常情况，不打扰用户。
    }
  }

  /// 到期提醒重排：看板清单还没回来时它自己会等下一次。
  Future<void> _refreshDueReminders() async {
    try {
      await _ref.read(dueReminderServiceProvider).sync();
    } catch (_) {
      // 同上：提醒是附加能力。
    }
  }

  /// 日历同步把新账号的到期卡片补进系统日历（未开启时它是空操作）。
  Future<void> _pullCalendar() async {
    try {
      await _ref.read(calendarSyncProvider).pullChanges();
    } catch (_) {
      // 没授权日历、或对方暂时连不上，都留给下一次。
    }
  }

  Future<void> removeAccount(String accountId) async {
    final settings = await _load();
    await _save(settings.withoutAccount(accountId));
    // 账号已从配置里摘掉；再把本地缓存副本清掉，磁盘上不留它的东西。
    final stores = _ref.read(localStoreFactoryProvider);
    unawaited(stores.forAccount(accountId).wipe());
    stores.forget(accountId);
    await _afterAccountChanged();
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
    final updated = old.copyWith(
      baseUrl: baseUrl,
      username: username,
      appPassword: appPassword,
    );
    await _save(settings.withAccount(updated));
    // 重新登录就是为了把 401 修好：凭证换掉之后立刻把失效标记清掉，
    // 再让同步和推送按新凭证重新开工，不用用户再点一次「立即同步」。
    _ref.read(authInvalidAccountProvider.notifier).clear();
    unawaited(_ref.read(syncControllerProvider.notifier).reload());
    unawaited(_restartNotificationChannel());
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

  // ------------------------------------------------------------------ 锁屏

  /// 锁屏总开关。打开前必须先有密码——没有密码的锁屏等于把用户自己关在外面。
  Future<bool> setLockEnabled(bool enabled) async {
    final settings = await _load();
    if (enabled && !settings.hasLockPassword) return false;
    if (settings.lockEnabled == enabled) return true;
    await _save(settings.copyWith(lockEnabled: enabled));
    return true;
  }

  /// 生物认证开关。只影响锁屏上那个按钮，不影响密码解锁。
  Future<void> setLockBiometric(bool enabled) async {
    final settings = await _load();
    if (settings.lockBiometric == enabled) return;
    await _save(settings.copyWith(lockBiometric: enabled));
  }

  /// 空闲多久自动锁。
  Future<void> setLockIdle(DeckAutoLock idle) async {
    final settings = await _load();
    if (settings.lockIdle == idle) return;
    await _save(settings.copyWith(lockIdle: idle));
  }

  /// 设置/修改解锁密码：只存 PBKDF2 摘要，明文不落盘。
  Future<void> setLockPassword(String password) async {
    final hash = await LockPassword.hash(password);
    final settings = await _load();
    await _save(settings.copyWith(lockPasswordHash: hash));
  }

  /// 取消锁屏：清掉密码并把总开关关掉，免得留下「有密码但开关关着」的状态。
  Future<void> clearLockPassword() async {
    final settings = await _load();
    await _save(settings.copyWith(
      clearLockPassword: true,
      lockEnabled: false,
    ));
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
    // 走池子里的那份，不要临时 create：那会多开一条连接且没人关。
    final client = _ref.read(deckClientFactoryProvider).clientFor(account);
    final name = await client.fetchDisplayName();
    if (name != null) await renameDisplayName(accountId, name);
  }

  void _resetBoardSelection() {
    _ref.read(selectedBoardIdProvider.notifier).state = null;
    _ref.invalidate(boardsProvider);
    _ref.invalidate(boardRemoteProvider);
  }
}
