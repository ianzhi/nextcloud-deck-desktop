// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// 锁屏密码的慢哈希。
///
/// 存的是 `pbkdf2-sha256$迭代$盐$摘要`（盐与摘要都走 base64）。为什么不用
/// 明文或 sha256：
/// - 这个密码只保护「离开座位时别人看不到内容」，但它和登录密码是两回事，
///   不该让拿到配置文件的人一眼读出来（用户很可能复用自己的常用密码）。
/// - PBKDF2 让暴力试错变慢，配合锁屏本身的失败冷却，够用。
///
/// 计算放独立 isolate：20 万次 HMAC 在纯 Dart 里要几百毫秒，跑在主 isolate
/// 上会把锁屏界面的输入卡掉。代价是每次解锁多一次 isolate 启动（~10ms）。
class LockPassword {
  const LockPassword._();

  /// 迭代次数：本机实测 20 万次要 1.3 秒（JIT），6 万次 0.4 秒（AOT 约一半），
  /// 正好是「输完密码点解锁，转一下就好」的量级。再高就成了每次解锁都得等。
  ///
  /// 这个值同时写进哈希串里，以后想调高不用管老条目——校验时按串里的数字算。
  static const int iterations = 60000;

  static const int _saltLength = 16;
  static const int _keyLength = 32;
  static const String _prefix = 'pbkdf2-sha256';

  /// 最短长度。再短就不是保护而是心理安慰了；上限只挡一下误粘贴超长文本。
  static const int minLength = 6;
  static const int maxLength = 128;

  static bool isAcceptable(String password) =>
      password.length >= minLength && password.length <= maxLength;

  /// 强度评估，只用来给界面上的那三条小横条。
  static int strength(String password) {
    if (password.isEmpty) return 0;
    var score = 0;
    if (password.length >= 8) score++;
    if (password.length >= 12) score++;
    final hasLetter = RegExp(r'[A-Za-z]').hasMatch(password);
    final hasDigit = RegExp(r'\d').hasMatch(password);
    final hasSymbol = RegExp(r'[^A-Za-z0-9]').hasMatch(password);
    if (hasLetter && hasDigit) score++;
    if (hasSymbol) score++;
    if (RegExp(r'^(.)\1+$').hasMatch(password)) score = 1;
    if (const ['123456', 'password', '111111', '000000', 'abc123', 'qwerty']
        .contains(password.toLowerCase())) {
      score = 1;
    }
    return score.clamp(1, 3);
  }

  static Future<String> hash(String password) =>
      Isolate.run(() => _hash(password));

  /// 校验。哈希串格式不认识时一律返回 false（宁可让用户走账号强解锁）。
  static Future<bool> verify(String password, String stored) =>
      Isolate.run(() => _verify(password, stored));

  static String _hash(String password) {
    final random = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(_saltLength, (_) => random.nextInt(256)),
    );
    final digest = _pbkdf2(password, salt, iterations, _keyLength);
    return '$_prefix\$$iterations\$${base64Encode(salt)}\$${base64Encode(digest)}';
  }

  static bool _verify(String password, String stored) {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts[0] != _prefix) return false;
    final rounds = int.tryParse(parts[1]);
    if (rounds == null || rounds <= 0 || rounds > 1000000) return false;
    late final Uint8List salt;
    late final Uint8List expected;
    try {
      salt = base64Decode(parts[2]);
      expected = base64Decode(parts[3]);
    } catch (_) {
      return false;
    }
    if (salt.isEmpty || expected.isEmpty) return false;
    final actual = _pbkdf2(password, salt, rounds, expected.length);
    return _constantTimeEquals(actual, expected);
  }

  /// 不因为「第几位不同」提前返回：比较耗时和内容无关。
  static bool _constantTimeEquals(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// PBKDF2-HMAC-SHA256。
  ///
  /// 只算一个块：我们要 32 字节，正好等于 SHA256 的输出长度，所以省掉外层循环。
  static Uint8List _pbkdf2(
    String password,
    Uint8List salt,
    int iterations,
    int keyLength,
  ) {
    final hmac = Hmac(sha256, utf8.encode(password));
    final result = Uint8List(keyLength);
    var offset = 0;
    var block = 1;
    while (offset < keyLength) {
      final counter = Uint8List(4)..buffer.asByteData().setUint32(0, block);
      var u = Uint8List.fromList(hmac.convert([...salt, ...counter]).bytes);
      final t = Uint8List.fromList(u);
      for (var round = 1; round < iterations; round++) {
        u = Uint8List.fromList(hmac.convert(u).bytes);
        for (var i = 0; i < t.length; i++) {
          t[i] ^= u[i];
        }
      }
      final take = min(keyLength - offset, t.length);
      result.setRange(offset, offset + take, t);
      offset += take;
      block++;
    }
    return result;
  }
}
