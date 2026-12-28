// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/user_profile.dart';
import 'package:flutter_nc_deck/src/providers/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 个人资料：进「个人资料」页才拉，拉一次放这儿。
///
/// 不进页面就没人 watch，也就不会打这个请求——启动与切看板都不碰它。
class UserProfileNotifier extends AsyncNotifier<UserProfile?> {
  @override
  Future<UserProfile?> build() async {
    final client = ref.watch(deckClientProvider);
    if (client == null) return null;
    return client.fetchUserProfile();
  }

  /// 手动重拉（下拉刷新、上传头像之后）。
  Future<void> refresh() async {
    final client = ref.read(deckClientProvider);
    if (client == null) return;
    state = await AsyncValue.guard(client.fetchUserProfile);
  }
}

final userProfileProvider =
    AsyncNotifierProvider<UserProfileNotifier, UserProfile?>(
        UserProfileNotifier.new);

/// 在线状态 + 状态消息。
///
/// 设置页首组要显示当前状态，所以它比资料更早被用到；写操作走「先改界面、
/// 再发请求、失败回滚」，和看板那边的写法一致——四档切换不该等一个来回。
class UserStatusNotifier extends AsyncNotifier<UserStatus?> {
  @override
  Future<UserStatus?> build() async {
    final client = ref.watch(deckClientProvider);
    if (client == null) return null;
    return client.fetchUserStatus();
  }

  /// 保存一次改动。三者互斥地组合：
  /// - [presence] 换档位（和当前一致就不发请求）；
  /// - [clearMessage] 清掉状态消息；
  /// - [message] 写一条新消息（带 emoji 与自动清除时间）。
  ///
  /// 成功后重拉一次拿服务器权威值（它可能把隐身折成离线、把 clearAt 归一）；
  /// 失败就把乐观改的那份退回去，并把异常抛给界面去提示。
  Future<void> save({
    UserPresence? presence,
    String? message,
    String? icon,
    DateTime? clearAt,
    bool clearMessage = false,
  }) async {
    final client = ref.read(deckClientProvider);
    if (client == null) return;
    final before = state.valueOrNull;

    if (before != null) {
      state = AsyncData(before.copyWith(
        presence: presence,
        message: message,
        icon: icon,
        clearAt: clearAt,
        clearMessage: clearMessage,
      ));
    }

    try {
      if (presence != null && presence != before?.presence) {
        await client.setPresence(presence);
      }
      final text = message?.trim() ?? '';
      if (clearMessage) {
        await client.clearStatusMessage();
      } else if (text.isNotEmpty) {
        await client.setStatusMessage(
          message: text,
          icon: icon,
          clearAt: clearAt,
        );
      }
      state = AsyncData(await client.fetchUserStatus());
    } catch (error, stack) {
      if (before != null) {
        state = AsyncData(before);
      } else {
        state = AsyncError(error, stack);
      }
      rethrow;
    }
  }
}

final userStatusProvider =
    AsyncNotifierProvider<UserStatusNotifier, UserStatus?>(
        UserStatusNotifier.new);

/// 头像的版本号：上传 / 恢复默认之后 +1。
///
/// 头像地址是按 uid 和尺寸拼的，地址不变、`Image.network` 就会一直拿内存里
/// 那张旧图。所有头像 widget 都听这个数，变了就把 `?v=` 换掉重新取。
