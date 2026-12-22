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

/// 随应用一起分发的第三方组件，按名字排序。
const List<ThirdPartyPackage> thirdPartyPackages = [
  ThirdPartyPackage(
    name: 'args',
    version: '2.7.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/core/tree/main/pkgs/args',
  ),
  ThirdPartyPackage(
    name: 'async',
    version: '2.11.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/async',
  ),
  ThirdPartyPackage(
    name: 'boolean_selector',
    version: '2.1.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/boolean_selector',
  ),
  ThirdPartyPackage(
    name: 'characters',
    version: '1.3.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/characters',
  ),
  ThirdPartyPackage(
    name: 'clock',
    version: '1.1.1',
    license: 'Apache-2.0',
    url: 'https://github.com/dart-lang/clock',
  ),
  ThirdPartyPackage(
    name: 'collection',
    version: '1.18.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/collection',
  ),
  ThirdPartyPackage(
    name: 'cross_file',
    version: '0.3.4+2',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/cross_file',
  ),
  ThirdPartyPackage(
    name: 'crypto',
    version: '3.0.8',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/core/tree/main/pkgs/crypto',
  ),
  ThirdPartyPackage(
    name: 'cupertino_icons',
    version: '1.0.8',
    license: 'MIT',
    url: 'https://github.com/flutter/packages/tree/main/third_party/packages/cupertino_icons',
  ),
  ThirdPartyPackage(
    name: 'dbus',
    version: '0.7.12',
    license: 'MPL-2.0',
    url: 'https://github.com/canonical/dbus.dart',
  ),
  ThirdPartyPackage(
    name: 'dio',
    version: '5.11.1',
    license: 'MIT',
    url: 'https://github.com/cfug/dio/blob/main/dio',
  ),
  ThirdPartyPackage(
    name: 'dio_web_adapter',
    version: '2.2.2',
    license: 'MIT',
    url: 'https://github.com/cfug/dio/blob/main/plugins/web_adapter',
  ),
  ThirdPartyPackage(
    name: 'fake_async',
    version: '1.3.1',
    license: 'Apache-2.0',
    url: 'https://github.com/dart-lang/fake_async',
  ),
  ThirdPartyPackage(
    name: 'ffi',
    version: '2.1.3',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/native/tree/main/pkgs/ffi',
  ),
  ThirdPartyPackage(
    name: 'file',
    version: '7.0.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/tools/tree/main/pkgs/file',
  ),
  ThirdPartyPackage(
    name: 'file_picker',
    version: '8.3.2',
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
    name: 'flutter_local_notifications_linux',
    version: '4.0.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/MaikuB/flutter_local_notifications/tree/master/flutter_local_notifications',
  ),
  ThirdPartyPackage(
    name: 'flutter_local_notifications_platform_interface',
    version: '7.2.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/MaikuB/flutter_local_notifications/tree/master/flutter_local_notifications_platform_interface',
  ),
  ThirdPartyPackage(
    name: 'flutter_plugin_android_lifecycle',
    version: '2.0.22',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/flutter_plugin_android_lifecycle',
  ),
  ThirdPartyPackage(
    name: 'flutter_riverpod',
    version: '2.6.1',
    license: 'MIT',
    url: 'https://github.com/rrousselGit/riverpod',
  ),
  ThirdPartyPackage(
    name: 'http_parser',
    version: '4.0.2',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/http_parser',
  ),
  ThirdPartyPackage(
    name: 'intl',
    version: '0.19.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/i18n/tree/main/pkgs/intl',
  ),
  ThirdPartyPackage(
    name: 'leak_tracker',
    version: '10.0.4',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/leak_tracker/tree/main/pkgs/leak_tracker',
  ),
  ThirdPartyPackage(
    name: 'leak_tracker_flutter_testing',
    version: '3.0.3',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/leak_tracker/tree/main/pkgs/leak_tracker_flutter_testing',
  ),
  ThirdPartyPackage(
    name: 'leak_tracker_testing',
    version: '3.0.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/leak_tracker/tree/main/pkgs/leak_tracker_testing',
  ),
  ThirdPartyPackage(
    name: 'lints',
    version: '3.0.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/lints',
  ),
  ThirdPartyPackage(
    name: 'matcher',
    version: '0.12.16+1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/matcher',
  ),
  ThirdPartyPackage(
    name: 'material_color_utilities',
    version: '0.8.0',
    license: 'Apache-2.0',
    url: 'https://github.com/material-foundation/material-color-utilities/tree/main/dart',
  ),
  ThirdPartyPackage(
    name: 'menu_base',
    version: '0.1.1',
    license: 'MIT',
    url: 'https://github.com/leanflutter/menu_base',
  ),
  ThirdPartyPackage(
    name: 'meta',
    version: '1.12.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/sdk/tree/main/pkg/meta',
  ),
  ThirdPartyPackage(
    name: 'mime',
    version: '2.1.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/tools/tree/main/pkgs/mime',
  ),
  ThirdPartyPackage(
    name: 'path',
    version: '1.9.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/path',
  ),
  ThirdPartyPackage(
    name: 'path_provider',
    version: '2.1.5',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider',
  ),
  ThirdPartyPackage(
    name: 'path_provider_android',
    version: '2.2.10',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_android',
  ),
  ThirdPartyPackage(
    name: 'path_provider_foundation',
    version: '2.4.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_foundation',
  ),
  ThirdPartyPackage(
    name: 'path_provider_linux',
    version: '2.2.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_linux',
  ),
  ThirdPartyPackage(
    name: 'path_provider_platform_interface',
    version: '2.1.2',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_platform_interface',
  ),
  ThirdPartyPackage(
    name: 'path_provider_windows',
    version: '2.3.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/path_provider/path_provider_windows',
  ),
  ThirdPartyPackage(
    name: 'petitparser',
    version: '6.0.2',
    license: 'MIT',
    url: 'https://github.com/petitparser/dart-petitparser',
  ),
  ThirdPartyPackage(
    name: 'platform',
    version: '3.1.6',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/core/tree/main/pkgs/platform',
  ),
  ThirdPartyPackage(
    name: 'plugin_platform_interface',
    version: '2.1.8',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/plugin_platform_interface',
  ),
  ThirdPartyPackage(
    name: 'riverpod',
    version: '2.6.1',
    license: 'MIT',
    url: 'https://github.com/rrousselGit/riverpod',
  ),
  ThirdPartyPackage(
    name: 'screen_retriever',
    version: '0.1.9',
    license: 'MIT',
    url: 'https://github.com/leanflutter/screen_retriever',
  ),
  ThirdPartyPackage(
    name: 'shared_preferences',
    version: '2.3.3',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences',
  ),
  ThirdPartyPackage(
    name: 'shared_preferences_android',
    version: '2.3.2',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_android',
  ),
  ThirdPartyPackage(
    name: 'shared_preferences_foundation',
    version: '2.5.4',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_foundation',
  ),
  ThirdPartyPackage(
    name: 'shared_preferences_linux',
    version: '2.4.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_linux',
  ),
  ThirdPartyPackage(
    name: 'shared_preferences_platform_interface',
    version: '2.4.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_platform_interface',
  ),
  ThirdPartyPackage(
    name: 'shared_preferences_web',
    version: '2.4.3',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_web',
  ),
  ThirdPartyPackage(
    name: 'shared_preferences_windows',
    version: '2.4.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/shared_preferences/shared_preferences_windows',
  ),
  ThirdPartyPackage(
    name: 'shortid',
    version: '0.1.2',
    license: 'BSD-3-Clause',
    url: 'https://github.com/0xff00ff/shortid',
  ),
  ThirdPartyPackage(
    name: 'source_span',
    version: '1.10.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/source_span',
  ),
  ThirdPartyPackage(
    name: 'sqflite',
    version: '2.3.3+1',
    license: 'BSD-2-Clause',
    url: 'https://github.com/tekartik/sqflite/tree/master/sqflite',
  ),
  ThirdPartyPackage(
    name: 'sqflite_common',
    version: '2.5.4',
    license: 'BSD-2-Clause',
    url: 'https://github.com/tekartik/sqflite/tree/master/sqflite_common',
  ),
  ThirdPartyPackage(
    name: 'sqflite_common_ffi',
    version: '2.3.3',
    license: 'BSD-2-Clause',
    url: 'https://github.com/tekartik/sqflite/tree/master/sqflite_common_ffi',
  ),
  ThirdPartyPackage(
    name: 'sqlite3',
    version: '2.4.7',
    license: 'MIT',
    url: 'https://github.com/simolus3/sqlite3.dart/tree/main/sqlite3',
  ),
  ThirdPartyPackage(
    name: 'stack_trace',
    version: '1.11.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/stack_trace',
  ),
  ThirdPartyPackage(
    name: 'state_notifier',
    version: '1.0.0',
    license: 'MIT',
    url: 'https://github.com/rrousselGit/state_notifier',
  ),
  ThirdPartyPackage(
    name: 'stream_channel',
    version: '2.1.2',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/stream_channel',
  ),
  ThirdPartyPackage(
    name: 'string_scanner',
    version: '1.2.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/string_scanner',
  ),
  ThirdPartyPackage(
    name: 'synchronized',
    version: '3.1.0+1',
    license: 'MIT',
    url: 'https://github.com/tekartik/synchronized.dart/tree/master/synchronized',
  ),
  ThirdPartyPackage(
    name: 'term_glyph',
    version: '1.2.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/term_glyph',
  ),
  ThirdPartyPackage(
    name: 'test_api',
    version: '0.7.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/test/tree/master/pkgs/test_api',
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
    name: 'typed_data',
    version: '1.3.2',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/typed_data',
  ),
  ThirdPartyPackage(
    name: 'url_launcher',
    version: '6.3.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher',
  ),
  ThirdPartyPackage(
    name: 'url_launcher_android',
    version: '6.3.9',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_android',
  ),
  ThirdPartyPackage(
    name: 'url_launcher_ios',
    version: '6.3.3',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_ios',
  ),
  ThirdPartyPackage(
    name: 'url_launcher_linux',
    version: '3.2.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_linux',
  ),
  ThirdPartyPackage(
    name: 'url_launcher_macos',
    version: '3.2.2',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_macos',
  ),
  ThirdPartyPackage(
    name: 'url_launcher_platform_interface',
    version: '2.3.2',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_platform_interface',
  ),
  ThirdPartyPackage(
    name: 'url_launcher_web',
    version: '2.3.3',
    license: 'Apache-2.0',
    url: 'https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_web',
  ),
  ThirdPartyPackage(
    name: 'url_launcher_windows',
    version: '3.1.4',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/url_launcher/url_launcher_windows',
  ),
  ThirdPartyPackage(
    name: 'vector_math',
    version: '2.1.4',
    license: 'BSD-3-Clause',
    url: 'https://github.com/google/vector_math.dart',
  ),
  ThirdPartyPackage(
    name: 'vm_service',
    version: '14.2.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/sdk/tree/main/pkg/vm_service',
  ),
  ThirdPartyPackage(
    name: 'web',
    version: '1.1.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/web',
  ),
  ThirdPartyPackage(
    name: 'web_socket',
    version: '1.0.1',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/http/tree/master/pkgs/web_socket',
  ),
  ThirdPartyPackage(
    name: 'web_socket_channel',
    version: '3.0.3',
    license: 'BSD-3-Clause',
    url: 'https://github.com/dart-lang/http/tree/master/pkgs/web_socket_channel',
  ),
  ThirdPartyPackage(
    name: 'win32',
    version: '5.5.4',
    license: 'BSD-3-Clause',
    url: 'https://github.com/halildurmus/win32',
  ),
  ThirdPartyPackage(
    name: 'window_manager',
    version: '0.3.9',
    license: 'MIT',
    url: 'https://github.com/leanflutter/window_manager',
  ),
  ThirdPartyPackage(
    name: 'xdg_directories',
    version: '1.1.0',
    license: 'BSD-3-Clause',
    url: 'https://github.com/flutter/packages/tree/main/packages/xdg_directories',
  ),
  ThirdPartyPackage(
    name: 'xml',
    version: '6.5.0',
    license: 'MIT',
    url: 'https://github.com/renggli/dart-xml',
  ),
];
