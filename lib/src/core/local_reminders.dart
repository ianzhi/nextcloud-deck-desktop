// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'reminders.dart';

/// 建一个能用系统通知排期的调度器；不支持的平台返回 null。
ReminderScheduler? createReminderScheduler() {
  // 测试环境里没有平台通道，也不能留下等 3 秒的定时器：直接当成不支持。
  if (Platform.environment['FLUTTER_TEST'] == 'true') return null;
  if (Platform.isAndroid) {
    // 工程里刻意**没开** core library desugaring：它会把 androidx.window
    // 用到的 java.util.function.Consumer 改写成 j$.util.function.Consumer，
    // 系统里的 androidx.window.extensions 认不出来，启动即
    // NoSuchMethodError: addWindowLayoutInfoListener。代价是 Java 8 新 API
    // 只能用系统自带的，所以 Android 8.0 以下不排通知（那时也没有通知渠道）。
    final sdk = int.tryParse(
          RegExp(r'SDK (\d+)').firstMatch(Platform.operatingSystemVersion)
                  ?.group(1) ??
              '',
        ) ??
        0;
    return sdk >= 26 ? LocalReminderScheduler() : null;
  }
  if (Platform.isMacOS || Platform.isLinux) return LocalReminderScheduler();
  return null;
}

/// 系统本地通知实现（flutter_local_notifications）。
///
/// 排的是**绝对时刻**：Deck 的到期日是带时区的时间戳，转成本地时间后再
/// 当 UTC 交给 tz 也一样是同一个瞬间，所以不必依赖系统时区数据库的名字。
class LocalReminderScheduler implements ReminderScheduler {
  LocalReminderScheduler({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const _channelId = 'deck_due_dates';
  static const _channelName = '到期提醒';
  static const _channelDescription = '卡片到期日的本地提醒';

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
    );
    await _plugin.initialize(settings);
    _initialized = true;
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

  @override
  Future<void> replaceAll(List<DueReminder> reminders) async {
    await _ensureInit();
    await _plugin.cancelAll();
    for (final reminder in reminders) {
      await _plugin.zonedSchedule(
        reminder.id,
        reminder.title,
        reminder.body,
        tz.TZDateTime.from(reminder.at.toUtc(), tz.UTC),
        _details,
        // 老版本插件（17.x）要求显式声明 iOS 的日期解释方式，Android 不看这个。
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  @override
  Future<void> cancelAll() async {
    await _ensureInit();
    await _plugin.cancelAll();
  }
}
