// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/updater.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('版本比较', () {
    test('按数字段比较，而不是字符串', () {
      expect(compareVersions('0.1.10', '0.1.9'), greaterThan(0));
      expect(compareVersions('0.2.0', '0.1.99'), greaterThan(0));
      expect(compareVersions('1.0.0', '0.9.9'), greaterThan(0));
      expect(compareVersions('0.1.0', '0.1.0'), 0);
      expect(compareVersions('0.1.0', '0.1.1'), lessThan(0));
    });

    test('段数不同时缺的补 0', () {
      expect(compareVersions('1.0', '1.0.0'), 0);
      expect(compareVersions('1.0.1', '1.0'), greaterThan(0));
    });

    test('带 build 号与预发布后缀也能比', () {
      expect(compareVersions('0.1.0+12', '0.1.0'), 0);
      expect(compareVersions('0.2.0-beta.1', '0.1.9'), greaterThan(0));
    });
  });

  group('解析 Release', () {
    Map<String, dynamic> releaseJson({
      String tag = 'v0.1.1',
      bool withDmg = true,
      bool withSha = true,
    }) =>
        {
          'tag_name': tag,
          'body': '**Deck Desktop 0.1.1**\n\n- 修了拖动\n- 加了多账号',
          'published_at': '2026-12-18T02:00:00Z',
          'assets': [
            if (withDmg)
              {
                'name': 'Deck-Desktop-0.1.1-macos.dmg',
                'browser_download_url':
                    'https://example.com/Deck-Desktop-0.1.1-macos.dmg',
                'size': 22020096,
              },
            if (withSha)
              {
                'name': 'Deck-Desktop-0.1.1-macos.dmg.sha256',
                'browser_download_url':
                    'https://example.com/Deck-Desktop-0.1.1-macos.dmg.sha256',
                'size': 90,
              },
            {
              'name': 'Deck-Desktop-0.1.1-macos.zip',
              'browser_download_url': 'https://example.com/whatever.zip',
              'size': 1,
            },
          ],
        };

    test('挑出 dmg 与 sha256，去掉 tag 的 v', () {
      final release = UpdateService.parseRelease(releaseJson())!;
      expect(release.version, '0.1.1');
      expect(release.dmgUrl, endsWith('-macos.dmg'));
      expect(release.sha256Url, endsWith('-macos.dmg.sha256'));
      expect(release.sizeBytes, 22020096);
      expect(release.sizeText, '21.0 MB');
      expect(release.notes, contains('修了拖动'));
      expect(release.publishedAt, isNotNull);
    });

    test('没有 dmg 就返回 null（宁可报错也不要装错东西）', () {
      expect(UpdateService.parseRelease(releaseJson(withDmg: false)), isNull);
    });

    test('没有 sha256 也返回 null：没校验的包不装', () {
      expect(UpdateService.parseRelease(releaseJson(withSha: false)), isNull);
    });

    test('tag 不带 v 也能解析', () {
      final release =
          UpdateService.parseRelease(releaseJson(tag: '0.3.2'))!;
      expect(release.version, '0.3.2');
    });
  });

  group('按架构选包', () {
    Map<String, dynamic> withAssets(List<String> names, {String tag = 'v0.5.0'}) => {
          'tag_name': tag,
          'body': '',
          'assets': [
            for (final n in names)
              {
                'name': n,
                'browser_download_url': 'https://example.com/$n',
                'size': n.endsWith('.dmg') ? 13000000 : 90,
              },
          ],
        };

    const all = [
      'Deck-Desktop-0.5.0-macos-arm64.dmg',
      'Deck-Desktop-0.5.0-macos-arm64.dmg.sha256',
      'Deck-Desktop-0.5.0-macos-x64.dmg',
      'Deck-Desktop-0.5.0-macos-x64.dmg.sha256',
      'Deck-Desktop-0.5.0-macos.dmg',
      'Deck-Desktop-0.5.0-macos.dmg.sha256',
    ];

    test('Apple 芯片下 arm64 那份，不会去下通用包', () {
      final r = UpdateService.parseRelease(withAssets(all), abi: Abi.macosArm64)!;
      expect(r.dmgUrl, endsWith('-macos-arm64.dmg'));
      expect(r.sha256Url, endsWith('-macos-arm64.dmg.sha256'));
    });

    test('Intel 下 x64 那份', () {
      final r = UpdateService.parseRelease(withAssets(all), abi: Abi.macosX64)!;
      expect(r.dmgUrl, endsWith('-macos-x64.dmg'));
      expect(r.sha256Url, endsWith('-macos-x64.dmg.sha256'));
    });

    test('发布里只有通用包时（0.4.14 及更早）仍能拿到包', () {
      final onlyUniversal = withAssets(const [
        'Deck-Desktop-0.5.0-macos.dmg',
        'Deck-Desktop-0.5.0-macos.dmg.sha256',
      ]);
      final r = UpdateService.parseRelease(onlyUniversal, abi: Abi.macosArm64)!;
      expect(r.dmgUrl, endsWith('-macos.dmg'));
    });

    test('架构包缺 sha256 时退回通用包，不装没校验的包', () {
      final json = withAssets(const [
        'Deck-Desktop-0.5.0-macos-arm64.dmg',
        'Deck-Desktop-0.5.0-macos.dmg',
        'Deck-Desktop-0.5.0-macos.dmg.sha256',
      ]);
      final r = UpdateService.parseRelease(json, abi: Abi.macosArm64)!;
      expect(r.dmgUrl, endsWith('-macos.dmg'));
      expect(r.sha256Url, endsWith('-macos.dmg.sha256'));
    });

    test('架构名对得上（Intel 才用 x64）', () {
      expect(UpdateService.macAssetSuffix(abi: Abi.macosX64), 'x64');
      expect(UpdateService.macAssetSuffix(abi: Abi.macosArm64), 'arm64');
    });
  });

  group('检查更新', () {
    Map<String, dynamic> release({required String tag, required bool withDmg}) =>
        {
          'tag_name': tag,
          'body': 'body of $tag',
          'assets': [
            if (withDmg) ...[
              {
                'name': 'Deck-Desktop-${tag.replaceFirst('v', '')}-macos.dmg',
                'browser_download_url': 'https://example.com/$tag.dmg',
                'size': 20971520,
              },
              {
                'name':
                    'Deck-Desktop-${tag.replaceFirst('v', '')}-macos.dmg.sha256',
                'browser_download_url': 'https://example.com/$tag.dmg.sha256',
                'size': 90,
              },
            ],
          ],
        };

    UpdateService serviceWith(Map<String, Object> routes) {
      final dio = Dio();
      dio.httpClientAdapter = _FakeAdapter((options) {
        final body = routes[options.uri.toString()];
        if (body == null) return ResponseBody.fromString('not found', 404);
        return ResponseBody.fromString(jsonEncode(body), 200, headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        });
      });
      return UpdateService(
        dio: dio,
        feedUrl: 'https://api.test/releases/latest',
        runningAppPath: null,
      );
    }

    test('有新版本就返回它', () async {
      final service = serviceWith({
        'https://api.test/releases/latest':
            release(tag: 'v0.5.0', withDmg: true),
      });
      expect((await service.check(currentVersion: '0.4.9'))?.version, '0.5.0');
    });

    test('版本不新就当已是最新', () async {
      final service = serviceWith({
        'https://api.test/releases/latest':
            release(tag: 'v0.4.9', withDmg: true),
      });
      expect(await service.check(currentVersion: '0.4.9'), isNull);
    });

    test('最新发布没带 macOS 包就报错，不往旧版本回退', () async {
      final service = serviceWith({
        'https://api.test/releases/latest':
            release(tag: 'v0.5.0', withDmg: false),
      });
      await expectLater(
        service.check(currentVersion: '0.4.9'),
        throwsA(isA<UpdateException>()),
      );
    });
  });

  group('sha256', () {
    test('和系统的 shasum 结果一致', () async {
      final dir = Directory.systemTemp.createTempSync('deck-sha-');
      final f = File('${dir.path}/payload.bin')
        ..writeAsBytesSync(List.generate(300000, (i) => i % 251));
      expect(await sha256HexOfFile(f), await _shasum(f.path));
      dir.deleteSync(recursive: true);
    });
  });

  group('环境判断', () {
    test('不是从 .app 启动时不能自替换', () {
      final service = UpdateService(runningAppPath: null);
      expect(service.canSelfUpdate, isFalse);
      expect(
        () => service.installAndRestart('/tmp/nope.app'),
        throwsA(isA<UpdateException>()),
      );
    });

    test('父目录不可写时不能自替换', () async {
      final root = Directory.systemTemp.createTempSync('deck-ro-');
      final app = Directory('${root.path}/Deck Desktop.app')
        ..createSync(recursive: true);
      final service = UpdateService(runningAppPath: app.path);
      // 先确认可写场景是 true，避免测试本身没意义
      expect(service.canSelfUpdate, isTrue);

      await Process.run('chmod', ['a-w', root.path]);
      try {
        expect(service.canSelfUpdate, isFalse);
      } finally {
        await Process.run('chmod', ['u+w', root.path]);
        root.deleteSync(recursive: true);
      }
    });
  });

  group('换包脚本', () {
    test('旧进程已退出时替换成功、日志有记录', () async {
      final root = Directory.systemTemp.createTempSync('deck-swap-');
      final target = Directory('${root.path}/Deck Desktop.app')
        ..createSync(recursive: true);
      File('${target.path}/version.txt').writeAsStringSync('0.1.0');

      final payload = Directory('${root.path}/payload/Deck Desktop.app')
        ..createSync(recursive: true);
      File('${payload.path}/version.txt').writeAsStringSync('0.1.1');
      File('${payload.path}/新文件.txt').writeAsStringSync('只在新版本里');

      final log = File('${root.path}/swap.log');
      final result = await _runSwap(
        root: root,
        pid: 999999, // 不存在的进程，脚本应立刻往下走
        newApp: payload.path,
        target: target.path,
        log: log.path,
        relaunch: false,
      );

      expect(result.exitCode, 0, reason: 'stderr: ${result.stderr}');
      expect(File('${target.path}/version.txt').readAsStringSync(), '0.1.1');
      expect(File('${target.path}/新文件.txt').existsSync(), isTrue);
      expect(log.readAsStringSync(), contains('替换完成'));
      // 新包拷完后 payload 目录应被清掉
      expect(Directory('${root.path}/payload').existsSync(), isFalse);
      root.deleteSync(recursive: true);
    });

    test('目标目录只读时退出码 2，旧包保持原样', () async {
      final root = Directory.systemTemp.createTempSync('deck-swap-ro-');
      final holder = Directory('${root.path}/holder')..createSync(recursive: true);
      final target = Directory('${holder.path}/Deck Desktop.app')
        ..createSync(recursive: true);
      File('${target.path}/version.txt').writeAsStringSync('0.1.0');

      final payload = Directory('${root.path}/payload/Deck Desktop.app')
        ..createSync(recursive: true);
      File('${payload.path}/version.txt').writeAsStringSync('0.1.1');

      await Process.run('chmod', ['a-w', holder.path]);
      final log = File('${root.path}/swap.log');
      final result = await _runSwap(
        root: root,
        pid: 999999,
        newApp: payload.path,
        target: target.path,
        log: log.path,
        relaunch: false,
      );
      await Process.run('chmod', ['u+w', holder.path]);

      expect(result.exitCode, 2);
      expect(File('${target.path}/version.txt').readAsStringSync(), '0.1.0');
      expect(log.readAsStringSync(), contains('无法移动旧应用'));
      root.deleteSync(recursive: true);
    });

    test('脚本内容引用了参数与开关', () {
      final script = UpdateService.buildSwapScript(
        openCommand: '/usr/bin/open',
        relaunch: true,
      );
      expect(script, startsWith('#!/bin/bash'));
      expect(script, contains(r'PID="$1"'));
      expect(script, contains('kill -0'));
      expect(script, contains('xattr -dr com.apple.quarantine'));
      expect(script, contains(r'"$OPEN" -n "$TARGET"'));
      expect(
        UpdateService.buildSwapScript(relaunch: false),
        isNot(contains(r'"$OPEN" -n')),
      );
    });
  });
}

Future<ProcessResult> _runSwap({
  required Directory root,
  required int pid,
  required String newApp,
  required String target,
  required String log,
  required bool relaunch,
}) async {
  final script = File('${root.path}/swap.sh')
    ..writeAsStringSync(UpdateService.buildSwapScript(relaunch: relaunch));
  await Process.run('chmod', ['+x', script.path]);
  return Process.run(
    '/bin/bash',
    [script.path, '$pid', newApp, target, log],
  );
}

Future<String> _shasum(String path) async {
  final r = await Process.run('shasum', ['-a', '256', path]);
  return (r.stdout as String).split(' ').first.trim();
}

/// 只按 URL 返回固定内容的 HttpClientAdapter，测试里替掉真网络。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      handler(options);

  @override
  void close({bool force = false}) {}
}
