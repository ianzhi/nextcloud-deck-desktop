// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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

/// macOS 钥匙串 / Windows 凭据管理器 / Linux libsecret。
///
/// 注意：flutter_secure_storage 默认用「数据保护钥匙串」（iOS 风格），那条路
/// 要求应用带 keychain-access-groups entitlement；本项目的 dmg 是本地自签
/// （`CODE_SIGN_IDENTITY = "-"`），拿不到 entitlement，系统会直接返回
/// -34018 (errSecMissingEntitlement)。所以这里显式关掉数据保护钥匙串，
/// 改用传统「登录钥匙串」条目——自签应用也能读写，用户在下一次启动时
/// 由系统自行授权（同一份二进制不需要弹窗）。
class KeychainSecretStore implements SecretStore {
  KeychainSecretStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              // 只要设备解锁过就能读，并且不跟着 iCloud 钥匙串同步到别的机器。
              mOptions: MacOsOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
                synchronizable: false,
                usesDataProtectionKeychain: false,
              ),
            );

  final FlutterSecureStorage _storage;

  @override
  String? lastError;

  @override
  bool get isSecure => true;

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      lastError = '$e';
      rethrow;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (e) {
      lastError = '$e';
      rethrow;
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (e) {
      lastError = '$e';
      rethrow;
    }
  }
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
