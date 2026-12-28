// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:material_ui/material_ui.dart';

/// 头像缓存版本号：上传或恢复默认头像后 +1，[UserAvatar] 跟着重画，
/// `?v=` 一变 `Image.network` 才会重新去服务器取——URL 不变时它一直在
/// 内存里给旧图。
///
/// 这里故意不用 Riverpod：头像组件在侧栏、卡片、测试里到处被单点 pump，
/// 不能因此要求每个调用点都有 ProviderScope。
final ValueNotifier<int> avatarRevision = ValueNotifier<int>(0);

/// 换头像后调用一次，全应用的头像一起刷新。
void bumpAvatarRevision() => avatarRevision.value++;

/// 任意用户头像：走 Nextcloud 的 /avatar 接口（需要带 Basic 认证头，
/// 私有实例不带头会 401），拿不到就退回首字母色块，绝不影响主流程。
///
/// [uid] 是用户 id（Deck 的负责人字段存的也是它），[displayName] 只用来
/// 画字母块和提示，留空时按 uid 取首字母。
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.account,
    required this.uid,
    this.displayName,
    this.size = 20,
  });

  final DeckAccount? account;
  final String uid;
  final String? displayName;
  final double size;

  String get _avatarUrl {
    final px = (size * 2).round();
    return '${account!.baseUrl}/index.php/avatar/'
        '${Uri.encodeComponent(uid)}/$px';
  }

  String get _initials {
    final trimmed = (displayName ?? '').trim();
    final label = trimmed.isNotEmpty ? trimmed : uid.trim();
    if (label.isEmpty) return '?';
    final first = String.fromCharCode(label.runes.first);
    // 中文取最后一个字更像人名的缩写，英文取首字母。
    final isCjk = first.codeUnitAt(0) > 0x2E80;
    return (isCjk ? String.fromCharCode(label.runes.last) : first)
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: DeckPalette.accent.withValues(alpha: 0.22),
        shape: BoxShape.circle,
      ),
      child: Text(
        _initials,
        style: TextStyle(
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          color: DeckPalette.accent,
        ),
      ),
    );

    final current = account;
    // 没存密码时这个请求必然 401，白跑一趟还可能拖慢首帧，直接上字母块。
    if (current == null || current.appPassword.isEmpty) return fallback;

    return ValueListenableBuilder<int>(
      valueListenable: avatarRevision,
      builder: (context, revision, _) => ClipOval(
        child: Image.network(
          '$_avatarUrl?v=$revision',
          width: size,
          height: size,
          fit: BoxFit.cover,
          headers: {
            'Authorization': 'Basic '
                '${base64Encode(utf8.encode('${current.username}:${current.appPassword}'))}',
          },
          errorBuilder: (_, __, ___) => fallback,
          loadingBuilder: (context, child, progress) =>
              progress == null ? child : fallback,
        ),
      ),
    );
  }
}

/// 账号头像：就是「当前登录用户」的 [UserAvatar]。
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.account, this.size = 28});

  final DeckAccount account;
  final double size;

  @override
  Widget build(BuildContext context) {
    return UserAvatar(
      account: account,
      uid: account.username,
      displayName: account.label,
      size: size,
    );
  }
}

/// 卡片右下角的负责人头像：叠着排，超过 [max] 个就收成「+N」。
///
/// 只有一个人也照样显示——「这张卡归谁」用头像最省视线；叠放时每个头像
/// 带一圈卡片底色描边，边界才不会糊在一起。
class AssigneeAvatarStack extends StatelessWidget {
  const AssigneeAvatarStack({
    super.key,
    required this.account,
    required this.assignees,
    this.size = 18,
    this.max = 4,
  });

  final DeckAccount? account;

  /// uid → 显示名；取不到显示名的 uid 用 uid 当提示和首字母。
  final Map<String, String> assignees;

  final double size;
  final int max;

  /// 相邻头像重叠掉的比例：0.38 时露出来的部分仍然认得出是人脸。
  static const double _overlap = 0.38;

  @override
  Widget build(BuildContext context) {
    final uids = assignees.keys.where((uid) => uid.trim().isNotEmpty).toList();
    if (uids.isEmpty) return const SizedBox.shrink();

    final shown = uids.take(max).toList();
    final rest = uids.length - shown.length;
    final step = size * (1 - _overlap);
    // 每个头像都往左重叠一格，所以总宽 = 一个完整的 + 每个后续头像露出的部分。
    final width = size + step * (shown.length - 1 + (rest > 0 ? 1 : 0));

    return SizedBox(
      height: size,
      width: width,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: step * i,
              child: _Ringed(
                size: size,
                child: Tooltip(
                  message: _label(assignees[shown[i]] ?? shown[i]),
                  waitDuration: const Duration(milliseconds: 400),
                  child: UserAvatar(
                    account: account,
                    uid: shown[i],
                    displayName: assignees[shown[i]],
                    size: size,
                  ),
                ),
              ),
            ),
          if (rest > 0)
            Positioned(
              left: step * shown.length,
              child: _Ringed(
                size: size,
                child: Container(
                  width: size,
                  height: size,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: DeckPalette.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '+$rest',
                    style: TextStyle(
                      fontSize: size * 0.5,
                      fontWeight: FontWeight.w700,
                      color: DeckPalette.sub,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _label(String name) => name.trim().isEmpty ? '?' : name.trim();
}

/// 给头像套一圈卡片底色，叠放时彼此不糊在一起。
class _Ringed extends StatelessWidget {
  const _Ringed({required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        shape: BoxShape.circle,
      ),
      child: ClipOval(child: child),
    );
  }
}
