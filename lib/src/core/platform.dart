// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

/// 桌面平台：有原生窗口、托盘、dmg/安装包更新。
bool get isDesktopPlatform =>
    Platform.isMacOS || Platform.isWindows || Platform.isLinux;

/// 移动平台：窗口交给系统管理，没有托盘和自更新。
bool get isMobilePlatform => Platform.isAndroid || Platform.isIOS;
