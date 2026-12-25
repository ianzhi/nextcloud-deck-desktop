// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../core/config.dart';
import 'theme.dart';

/// 账号头像：优先用 Nextcloud 的 /avatar 接口（需要带 Basic 认证头，
/// 私有实例不带头会 401），拿不到就退回首字母色块，绝不影响主流程。
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({super.key, required this.account, this.size = 28});

  final DeckAccount account;
  final double size;

  String get _avatarUrl {
    final px = (size * 2).round();
    return '${account.baseUrl}/index.php/avatar/'
        '${Uri.encodeComponent(account.username)}/$px';
  }

  String get _initials {
    final label = account.label.trim();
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

    // 没存密码时这个请求必然 401，白跑一趟还可能拖慢首帧，直接上字母块。
    if (account.appPassword.isEmpty) return fallback;

    return ClipOval(
      child: Image.network(
        _avatarUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        headers: {
          'Authorization': 'Basic '
              '${base64Encode(utf8.encode('${account.username}:${account.appPassword}'))}',
        },
        errorBuilder: (_, __, ___) => fallback,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : fallback,
      ),
    );
  }
}
