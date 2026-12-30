// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/reminders.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// 点通知要去的卡片。
class NotificationTarget {
  const NotificationTarget({required this.boardId, required this.cardId});

  final int boardId;
  final int cardId;

  /// payload 就两段数字，不塞 JSON：系统通知里能少解析一步就少一步。
  String encode() => '$boardId:$cardId';

  static NotificationTarget? decode(String? payload) {
    if (payload == null) return null;
    final parts = payload.split(':');
    if (parts.length != 2) return null;
    final boardId = int.tryParse(parts[0]);
    final cardId = int.tryParse(parts[1]);
    if (boardId == null || cardId == null) return null;
    return NotificationTarget(boardId: boardId, cardId: cardId);
  }
}

/// 建一个能用系统通知排期的调度器；不支持的平台返回 null。
///
/// [onTap] 在用户点到期通知时回调，冷启动（进程被通知拉起）也会补一次；
/// [onPomodoroTap] 是点番茄钟结束通知的回调（不带卡片目标）。
ReminderScheduler? createReminderScheduler({
  void Function(NotificationTarget target)? onTap,
  void Function()? onPomodoroTap,
}) {
  // 测试环境里没有平台通道，也不能留下等 3 秒的定时器：直接当成不支持。
  if (Platform.environment['FLUTTER_TEST'] == 'true') return null;
  if (Platform.isAndroid) {
    // 工程里刻意**没开** core library desugaring：它会把 androidx.window
    // 用到的 java.util.function.Consumer 改写成 j$.util.function.Consumer，
    // 系统里的 androidx.window.extensions 认不出来，启动即
    // NoSuchMethodError: addWindowLayoutInfoListener。代价是 Java 8 新 API
    // 只能用系统自带的，所以 Android 8.0 以下不排通知（那时也没有通知渠道）。
    // Flutter 在 Android 上报的是 "Android 11 (API 30)"；更老的设备写
    // "(SDK 27)"。两种都认，认不出来就当支持——真排不上也只是没有提醒，
    // 不该因此把整条同步链路拖住。
    final raw = Platform.operatingSystemVersion;
    final match = RegExp(r'API (\d+)').firstMatch(raw) ??
        RegExp(r'SDK (\d+)').firstMatch(raw);
    final sdk = int.tryParse(match?.group(1) ?? '');
    DeckLog.instance.info('notify', 'reminders 解析 "$raw" → sdk=$sdk');
    if (sdk != null && sdk < 26) return null;
    return LocalReminderScheduler(
      onTap: onTap,
      onPomodoroTap: onPomodoroTap,
    );
  }
  if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
    return LocalReminderScheduler(
      onTap: onTap,
      onPomodoroTap: onPomodoroTap,
    );
  }
  return null;
}

/// 系统本地通知实现（flutter_local_notifications）。
///
/// 排的是**绝对时刻**：Deck 的到期日是带时区的时间戳，转成本地时间后再
/// 当 UTC 交给 tz 也一样是同一个瞬间，所以不必依赖系统时区数据库的名字。
class LocalReminderScheduler implements ReminderScheduler {
  LocalReminderScheduler({
    FlutterLocalNotificationsPlugin? plugin,
    this.onTap,
    this.onPomodoroTap,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final void Function(NotificationTarget target)? onTap;
  final void Function()? onPomodoroTap;
  bool _initialized = false;

  static const _channelId = 'deck_due_dates';
  static const _channelName = '到期提醒';
  static const _channelDescription = '卡片到期日的本地提醒';

  /// 番茄钟结束通知的独立渠道：用户可以单独关掉计时提醒，不影响到期提醒。
  static const _pomodoroChannelId = 'deck_pomodoro';
  static const _pomodoroChannelName = '番茄钟';
  static const _pomodoroChannelDescription = '专注与休息阶段结束提醒';

  /// 番茄钟只有一条可覆盖的排期通知，用固定的大 id，避开卡片 id。
  static const int pomodoroNotificationId = 2000000001;

  /// 番茄通知 payload 前缀；到期通知 payload 是 `boardId:cardId` 两段数字。
  static const String pomodoroPayload = 'pomodoro:end';

  /// 服务端通知走另一个渠道：用户可以在系统设置里单独关掉"动态"，而不
  /// 连带把到期提醒一起关掉。
  static const _pushChannelId = 'deck_server_activity';
  static const _pushChannelName = 'Deck 动态';

  static const _pushDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _pushChannelId,
      _pushChannelName,
      channelDescription: '卡片到期、被指派、有人评论等服务器通知',
      importance: Importance.high,
      priority: Priority.high,
    ),
    macOS: DarwinNotificationDetails(),
    linux: LinuxNotificationDetails(),
    windows: WindowsNotificationDetails(),
  );

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
    macOS: DarwinNotificationDetails(),
    linux: LinuxNotificationDetails(),
    windows: WindowsNotificationDetails(),
  );

  static const _pomodoroDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _pomodoroChannelId,
      _pomodoroChannelName,
      channelDescription: _pomodoroChannelDescription,
      importance: Importance.high,
      priority: Priority.high,
    ),
    macOS: DarwinNotificationDetails(),
    linux: LinuxNotificationDetails(),
    windows: WindowsNotificationDetails(),
  );

  Future<void> _ensureInit() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      macOS: DarwinInitializationSettings(
        // 权限统一在 requestPermission 里问，初始化时不弹窗。
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      linux: LinuxInitializationSettings(defaultActionName: 'Deck'),
      windows: WindowsInitializationSettings(
        // 开始菜单 / toast 标题里展示的应用名。
        appName: 'Deck Desktop',
        // 固定的 AUMID：Windows 按它归组通知与图标，升级后保持一致。
        appUserModelId: 'IanZhi.DeckDesktop',
        // 固定 GUID：通知激活回调的 COM 标识，不能每次启动随机生成，
        // 否则点击旧通知无法路由回当前实例。
        guid: '8f3b2a1c-6d4e-4f9a-b2c7-9e1d3a5f6042',
      ),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _handleResponse,
    );
    _initialized = true;
    // 冷启动：进程是被通知拉起来的，这时没有「点击事件」，只能问插件。
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _handleResponse(launch!.notificationResponse);
    }
  }

  void _handleResponse(NotificationResponse? response) {
    final payload = response?.payload;
    if (payload == pomodoroPayload) {
      onPomodoroTap?.call();
      return;
    }
    final target = NotificationTarget.decode(payload);
    if (target == null) return;
    onTap?.call(target);
  }

  @override
  Future<bool> requestPermission() async {
    await _ensureInit();
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      // 老系统上没有这个权限，返回 null 就当已授权。
      return granted ?? true;
    }
    if (Platform.isMacOS) {
      final macos = _plugin.resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin>();
      return await macos?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return true;
  }

  /// 取消所有「预排中」的到期通知，但保留番茄钟那条。
  ///
  /// 到期提醒都是 zonedSchedule 排到未来的，会出现在 pending 列表里；
  /// 服务端即时通知（showNow）不在这里，本来也不该被到期重排撤掉。
  Future<void> _cancelDueSchedules() async {
    final pending = await _plugin.pendingNotificationRequests();
    for (final request in pending) {
      if (request.id != pomodoroNotificationId) {
        await _plugin.cancel(id: request.id);
      }
    }
  }

  @override
  Future<void> cancelDueReminders() async {
    await _ensureInit();
    await _cancelDueSchedules();
  }

  @override
  Future<void> schedulePomodoroEnd({
    required DateTime at,
    required String title,
    String body = '',
  }) async {
    await _ensureInit();
    // 已过期的时刻交给 zonedSchedule 行为不确定（可能立即弹也可能抛），
    // 计时核心在恢复结算时也不会为过去的阶段重新排期。
    if (!at.isAfter(DateTime.now())) return;
    await _plugin.zonedSchedule(
      id: pomodoroNotificationId,
      title: title,
      body: body.isEmpty ? null : body,
      scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
      notificationDetails: _pomodoroDetails,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: pomodoroPayload,
    );
  }

  @override
  Future<void> cancelPomodoroEnd() async {
    await _ensureInit();
    await _plugin.cancel(id: pomodoroNotificationId);
  }

  @override
  Future<void> replaceAll(List<DueReminder> reminders) async {
    await _ensureInit();
    await _cancelDueSchedules();
    for (final reminder in reminders) {
      // 23.x 起全部改成命名参数，原来的 iOS 日期解释方式参数已经删掉。
      await _plugin.zonedSchedule(
        id: reminder.id,
        title: reminder.title,
        body: reminder.body,
        scheduledDate: tz.TZDateTime.from(reminder.at.toUtc(), tz.UTC),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload:
            NotificationTarget(boardId: reminder.boardId, cardId: reminder.id)
                .encode(),
      );
    }
  }

  @override
  Future<void> showNow({
    required int id,
    required String title,
    String body = '',
    int? boardId,
    int? cardId,
  }) async {
    await _ensureInit();
    final payload = (boardId != null && cardId != null)
        ? NotificationTarget(boardId: boardId, cardId: cardId).encode()
        : null;
    await _plugin.show(
      id: id,
      title: title,
      body: body.isEmpty ? null : body,
      notificationDetails: _pushDetails,
      payload: payload,
    );
  }

  @override
  Future<void> cancelAll() async {
    await _ensureInit();
    await _plugin.cancelAll();
  }
}
