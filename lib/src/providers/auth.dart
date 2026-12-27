// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/providers/core.dart';

/// 凭证失效的唯一出口。
///
/// 以前 401 只在 [DeckClient] 里被翻译成一句普通错误：谁碰到谁报错，同步队列
/// 继续重试、长连接继续重连、每个页面各弹一次「认证失败」。现在反过来——客户端
/// 只报告事实（[DeckClient.onUnauthorized]），状态集中记在这里：
///
/// - 界面在应用顶部显示一条横幅，点一下就跳到账号页重新登录；
/// - 同步队列与通知长连接看到它就不再打服务器（见 SyncController /
///   NotificationSync），避免一件注定失败的事情每 90 秒重来一次。
///
/// 只记 [accountId]：切到别的账号时它天然不再生效，切回来如果还是坏的也还
/// 会提示，不需要额外的清空逻辑。
class AuthInvalidNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  /// 幂等：并发请求同时 401 时只会写一次。
  void mark(String accountId) {
    if (state != accountId) state = accountId;
  }

  void clear() => state = null;
}

final authInvalidAccountProvider =
    NotifierProvider<AuthInvalidNotifier, String?>(AuthInvalidNotifier.new);

/// 当前账号的凭证是不是已经失效。切账号后自动变成 false。
final credentialsInvalidProvider = Provider<bool>((ref) {
  final bad = ref.watch(authInvalidAccountProvider);
  final account = ref.watch(activeAccountProvider);
  return account != null && bad == account.id;
});
