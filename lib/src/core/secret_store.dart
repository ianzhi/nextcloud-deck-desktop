// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 保存敏感数据（应用密码）的地方。
///
/// 抽成接口有两个原因：单测里不需要真的碰钥匙串；万一某个环境拿不到
/// 钥匙串（比如没签好 entitlements），上层还能退回本地存储而不是直接崩。
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// 这个实现是否把数据存在系统安全存储里（钥匙串 / KeyStore）。
  bool get isSecure;

  /// 最近一次失败的原因，用于在界面上解释「为什么密码没进钥匙串」。
  String? get lastError;
}

/// 应用密码现在随 [DeckSettings] 明文保存，系统钥匙串已经不用了。
///
/// 这一类只是给数据迁移链留个接口：早期版本把密码放进过钥匙串的位置，
/// 迁移步骤还会读一次、并清掉旧条目。真去访问钥匙串需要
/// `flutter_secure_storage` 插件，而它在 Android 上要求 compileSdk 36，
/// 会把整个应用的构建门槛一起抬上去，所以这里改成空实现：读到的永远是
/// 空值，写入和删除都是无操作。
class KeychainSecretStore implements SecretStore {
  @override
  String? lastError;

  @override
  bool get isSecure => false;

  @override
  Future<String?> read(String key) async => null;

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}
}

/// 单测 / 钥匙串不可用时的兜底。数据只在内存里，进程退出即消失。
class MemorySecretStore implements SecretStore {
  final Map<String, String> _data = {};

  @override
  String? get lastError => null;

  @override
  bool get isSecure => false;

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}
