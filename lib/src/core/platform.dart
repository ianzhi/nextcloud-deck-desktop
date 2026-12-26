// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

/// 桌面平台：有原生窗口、托盘、dmg/安装包更新。
bool get isDesktopPlatform =>
    Platform.isMacOS || Platform.isWindows || Platform.isLinux;

/// 移动平台：窗口交给系统管理，没有托盘和自更新。
bool get isMobilePlatform => Platform.isAndroid || Platform.isIOS;

/// 能不能在应用内自更新：现在只有 macOS 有一条完整链路
/// （下载 dmg → 校验 sha256 → 退出时换包）。Windows 的 exe 与 Linux 的 deb
/// 交给各自的包管理器，应用里只提供「去 Release 页面」。
bool get supportsSelfUpdate => Platform.isMacOS;

/// 能不能排本地通知。flutter_local_notifications 23 已经带 Windows 实现，但我们
/// 还没有在 Windows 上真机验证过，所以先如实说「不支持」，界面上不给一个按了
/// 没反应的开关；等 Windows 包实测过再打开。
bool get supportsLocalReminders =>
    Platform.isAndroid ||
    Platform.isIOS ||
    Platform.isMacOS ||
    Platform.isLinux;

/// 搜索快捷键的显示文案：跟着平台的主修饰键走，不写死 ⌘F。
String get searchShortcutLabel => Platform.isMacOS ? '⌘F' : 'Ctrl+F';
