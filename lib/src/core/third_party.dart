// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

// 由 tools/gen_third_party.dart 生成，不要手改。
// 改了依赖之后跑一次：dart run tools/gen_third_party.dart

/// 一个随包分发的第三方组件。
///
/// 协议名是从包里的 LICENSE 文件认出来的简称，认不出来就留空——
/// 空不代表没协议，只是没能自动判断，完整条文在应用内的许可文本里能看。
class ThirdPartyPackage {
  const ThirdPartyPackage({
    required this.name,
    required this.version,
    required this.license,
    required this.url,
  });

  final String name;
  final String version;

  /// 协议简称，例如 `MIT`、`Apache-2.0`、`BSD-3-Clause`；认不出来是空串。
  final String license;

  /// 仓库或主页地址；两者都没有时为空串。
  final String url;
}

/// pubspec.yaml 的 `dependencies:` 里直接写的第三方包，按名字排序。
const List<ThirdPartyPackage> thirdPartyPackages = [
  ThirdPartyPackage(
    name: 'crypto',
    version: '3.0.8',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/core/tree/main/pkgs/crypto',
  ),
  ThirdPartyPackage(
    name: 'cupertino_icons',
    version: '1.0.9',
    license: 'MIT',
    url: 'https://github.com/flutter/packages/tree/main/third_party/packages/cupertino_icons',
  ),
  ThirdPartyPackage(
    name: 'cupertino_ui',
    version: '1.1.8',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/cupertino_ui',
  ),
  ThirdPartyPackage(
    name: 'dio',
    version: '5.11.1',
    license: 'MIT',
    url: 'https://github.com/cfug/dio/blob/main/dio',
  ),
  ThirdPartyPackage(
    name: 'file_picker',
    version: '8.3.7',
    license: 'MIT',
    url: 'https://github.com/miguelpruivo/flutter_file_picker',
  ),
  ThirdPartyPackage(
    name: 'flutter_local_notifications',
    version: '17.2.4',
    license: 'BSD-3-Clause',
    url: 'https://github.com/MaikuB/flutter_local_notifications/tree/master/flutter_local_notifications',
  ),
  ThirdPartyPackage(
    name: 'flutter_riverpod',
    version: '2.6.1',
    license: 'MIT',
    url: 'https://github.com/rrousselGit/riverpod',
  ),
  ThirdPartyPackage(
    name: 'intl',
    version: '0.20.3',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/i18n/tree/main/pkgs/intl',
  ),
  ThirdPartyPackage(
    name: 'material_ui',
    version: '1.14.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/material_ui',
  ),
  ThirdPartyPackage(
    name: 'path_provider',
    version: '2.1.7',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider',
  ),
  ThirdPartyPackage(
    name: 'shared_preferences',
    version: '2.5.6',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences',
  ),
  ThirdPartyPackage(
    name: 'sqflite',
    version: '2.4.8',
    license: 'BSD-2-Clause',
    url: 'https://github.com/tekartik/sqflite/tree/master/sqflite',
  ),
  ThirdPartyPackage(
    name: 'sqflite_common_ffi',
    version: '2.4.8',
    license: 'BSD-2-Clause',
    url: 'https://github.com/tekartik/sqflite/tree/master/sqflite_common_ffi',
  ),
  ThirdPartyPackage(
    name: 'timezone',
    version: '0.9.4',
    license: 'BSD-2-Clause',
    url: 'https://github.com/srawlins/timezone',
  ),
  ThirdPartyPackage(
    name: 'tray_manager',
    version: '0.2.4',
    license: 'MIT',
    url: 'https://github.com/leanflutter/tray_manager',
  ),
  ThirdPartyPackage(
    name: 'url_launcher',
    version: '6.3.3',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher',
  ),
  ThirdPartyPackage(
    name: 'web_socket_channel',
    version: '3.0.3',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/http/tree/master/pkgs/web_socket_channel',
  ),
  ThirdPartyPackage(
    name: 'window_manager',
    version: '0.3.9',
    license: 'MIT',
    url: 'https://github.com/leanflutter/window_manager',
  ),
  ThirdPartyPackage(
    name: 'xml',
    version: '6.6.1',
    license: 'MIT',
    url: 'https://github.com/renggli/dart-xml',
  ),
];
