// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 个人资料 / 在线状态 / 头像版本的统一出口。
///
/// 业务实现在 `state/user_profile_controller.dart`，这里只按项目惯例转一手，
/// 界面与动作层统一从 `providers.dart` 取。
library;

export 'package:flutter_nc_deck/src/state/user_profile_controller.dart'
    show userProfileProvider, userStatusProvider;
