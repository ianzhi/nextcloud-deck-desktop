// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

// 生成 lib/src/core/third_party.dart：关于页要列的第三方组件清单。
//
//   dart run tools/gen_third_party.dart
//
// 只列 pubspec.yaml 里 `dependencies:` 直接写下的生产级依赖，间接依赖不算：
// 那份清单是给用户看「我直接用了谁」，几十个传递依赖只会淹掉重点。
// sdk 依赖（flutter、flutter_localizations）和仓库内的 path 依赖（app_kernel）
// 不是第三方，也跳过。
//
// 数据全部来自本地：pubspec.lock 定版本、pub 缓存里的 pubspec.yaml 提供
// 仓库地址、LICENSE 文件用来认协议。不联网，所以谁都能跑、结果可复现。
import 'dart:io';

import 'package:yaml/yaml.dart';

void main(List<String> args) {
  final root = Directory.current;
  final lock = File('${root.path}/pubspec.lock');
  if (!lock.existsSync()) {
    stderr.writeln('找不到 pubspec.lock，请在仓库根目录运行。');
    exit(1);
  }

  final cache = _pubCache();
  final packages = <_Pkg>[];

  final lockYaml = loadYaml(lock.readAsStringSync()) as Map;
  final entries = (lockYaml['packages'] as Map).entries.toList();
  for (final entry in entries) {
    final name = entry.key as String;
    final data = entry.value as Map;
    // pubspec.lock 里的 `dependency` 正好区分来源：只要 pubspec 的
    // `dependencies:` 里直接写的那些；dev 依赖和传递依赖都跳过。
    if (data['dependency'] != 'direct main') continue;
    if (data['source'] != 'hosted') continue;

    final version = (data['version'] as String).replaceAll('"', '');
    // 包的落地目录跟着 pub 源走（pub.dev / pub.flutter-io.cn / 其它镜像），
    // 所以别写死 pub.dev，挨个 hosted/* 找一遍。
    final dir = _hostedDir(cache, '$name-$version');
    final pubspec = File('${dir.path}/pubspec.yaml');
    String? url;
    var license = '';
    if (pubspec.existsSync()) {
      final yaml = loadYaml(pubspec.readAsStringSync()) as Map;
      url = _firstUrl(yaml);
      license = _detectLicense(dir);
    }
    packages.add(_Pkg(
      name: name,
      version: version,
      license: license,
      url: url,
    ));
  }

  packages.sort((a, b) => a.name.compareTo(b.name));

  final out = StringBuffer()
    ..writeln('// SPDX-FileCopyrightText: 2026 Ian Zhi')
    ..writeln('// SPDX-License-Identifier: AGPL-3.0-or-later')
    ..writeln()
    ..writeln('// 由 tools/gen_third_party.dart 生成，不要手改。')
    ..writeln('// 改了依赖之后跑一次：dart run tools/gen_third_party.dart')
    ..writeln()
    ..writeln('/// 一个随包分发的第三方组件。')
    ..writeln('///')
    ..writeln('/// 协议名是从包里的 LICENSE 文件认出来的简称，认不出来就留空——')
    ..writeln('/// 空不代表没协议，只是没能自动判断，完整条文在应用内的许可文本里能看。')
    ..writeln('class ThirdPartyPackage {')
    ..writeln('  const ThirdPartyPackage({')
    ..writeln('    required this.name,')
    ..writeln('    required this.version,')
    ..writeln('    required this.license,')
    ..writeln('    required this.url,')
    ..writeln('  });')
    ..writeln()
    ..writeln('  final String name;')
    ..writeln('  final String version;')
    ..writeln()
    ..writeln('  /// 协议简称，例如 `MIT`、`Apache-2.0`、`BSD-3-Clause`；认不出来是空串。')
    ..writeln('  final String license;')
    ..writeln()
    ..writeln('  /// 仓库或主页地址；两者都没有时为空串。')
    ..writeln('  final String url;')
    ..writeln('}')
    ..writeln()
    ..writeln('/// pubspec.yaml 的 `dependencies:` 里直接写的第三方包，按名字排序。')
    ..writeln('const List<ThirdPartyPackage> thirdPartyPackages = [');
  for (final pkg in packages) {
    out
      ..writeln('  ThirdPartyPackage(')
      ..writeln("    name: '${pkg.name}',")
      ..writeln("    version: '${pkg.version}',")
      ..writeln("    license: '${pkg.license}',")
      ..writeln("    url: '${pkg.url ?? ''}',")
      ..writeln('  ),');
  }
  out.writeln('];');

  final target = File('${root.path}/lib/src/core/third_party.dart');
  target.writeAsStringSync(out.toString());
  stdout.writeln('写入 ${target.path}：${packages.length} 个组件');
}

Directory _pubCache() {
  final fromEnv = Platform.environment['PUB_CACHE'];
  if (fromEnv != null && fromEnv.isNotEmpty) return Directory(fromEnv);
  final home = Platform.environment['HOME'] ?? '';
  return Directory('$home/.pub-cache');
}

/// 在 pub 缓存的各个 hosted 源目录里找某个包的实际落地目录。
/// 找不到时返回一个不存在的路径，调用方据此留空 url/协议。
Directory _hostedDir(Directory cache, String nameVersion) {
  final hosted = Directory('${cache.path}/hosted');
  if (hosted.existsSync()) {
    for (final source in hosted.listSync().whereType<Directory>()) {
      final candidate = Directory('${source.path}/$nameVersion');
      if (candidate.existsSync()) return candidate;
    }
  }
  return Directory('${cache.path}/hosted/pub.dev/$nameVersion');
}

String? _firstUrl(Map yaml) {
  for (final key in ['repository', 'homepage', 'issue_tracker']) {
    final value = yaml[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}

/// 从 LICENSE 里认常见协议。
///
/// 只看前几行里的标志句：包作者写 LICENSE 的方式千奇百怪，但 Apache / MIT /
/// BSD / GPL 的开头几乎是固定的，够用了。认不出来就返回空串，不硬猜。
String _detectLicense(Directory dir) {
  File? file;
  for (final name in ['LICENSE', 'LICENSE.md', 'LICENSE.txt', 'COPYING']) {
    final candidate = File('${dir.path}/$name');
    if (candidate.existsSync()) {
      file = candidate;
      break;
    }
  }
  if (file == null) return '';
  final text = file.readAsStringSync().toLowerCase();
  if (text.contains('apache license') && text.contains('version 2.0')) {
    return 'Apache-2.0';
  }
  // MPL 要放在 GPL 前面判：MPL 正文里也提到 GNU GPL，先判 GPL 会认错。
  if (text.contains('mozilla public license')) return 'MPL-2.0';
  if (text.contains('gnu affero general public license')) {
    return text.contains('version 3') ? 'AGPL-3.0' : 'AGPL';
  }
  if (text.contains('gnu lesser general public license')) return 'LGPL';
  if (text.contains('gnu general public license')) {
    return text.contains('version 3') ? 'GPL-3.0' : 'GPL-2.0';
  }
  if (text.contains('permission is hereby granted, free of charge')) {
    return 'MIT';
  }
  if (text.contains('redistribution and use in source and binary forms')) {
    if (text.contains('neither the name')) return 'BSD-3-Clause';
    return 'BSD-2-Clause';
  }
  if (text.contains('this is free and unencumbered software')) return 'Unlicense';
  if (text.contains('creative commons')) return 'CC';
  return '';
}

class _Pkg {
  _Pkg({
    required this.name,
    required this.version,
    required this.license,
    required this.url,
  });

  final String name;
  final String version;
  final String license;
  final String? url;
}
