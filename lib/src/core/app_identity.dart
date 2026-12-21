// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 应用身份：系统里显示的名字、窗口标题前缀、以及发给 Nextcloud 的 UA。
///
/// Nextcloud 的登录授权页和「设备与会话 / 应用密码」列表，显示的就是
/// 客户端请求里的 `User-Agent`。所以这个名字既是产品名，也是用户在
/// Nextcloud 后台辨认我们的唯一线索，别用框架默认的 `Dio/5.x`。
library;

import '../i18n/deck_strings.dart';

/// 产品名。macOS 的 CFBundleName / CFBundleDisplayName 也是这个。
const String appName = 'Deck Desktop';

/// 版本号，跟 pubspec.yaml 的 `version:` 前半段保持一致。
const String appVersion = '0.1.0';

/// 代码仓库与协议：「关于」页直接给出去，用户不用回 README 里找。
const String appRepoUrl = 'https://github.com/ianzhi/nextcloud-deck-desktop';
const String appLicense = 'AGPL-3.0';

/// 请求头里的版本串，形如 `Deck Desktop/0.1.0 (macOS)`。
const String appUserAgent = '$appName/$appVersion (macOS)';

/// 窗口标题：`Deck Desktop · 看板名 · N 张卡片`。
String windowTitleFor(String boardTitle, int cardCount) =>
    DeckStrings.current.windowTitle(boardTitle, cardCount);
