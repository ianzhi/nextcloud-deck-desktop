// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_nc_deck/src/core/migration.dart';
import 'package:flutter_test/flutter_test.dart';

/// 从沙盒版搬数据只能做一次：每次启动都去读旧容器会触发 macOS 的
/// 「想访问其他 App 的数据」授权弹窗。
void main() {
  late Directory home;

  setUp(() async {
    home = await Directory.systemTemp.createTemp('deck_migration_test');
  });

  tearDown(() async {
    if (home.existsSync()) await home.delete(recursive: true);
  });

  File marker() => File(
      '${home.path}/Library/Application Support/com.ianzhi.flutterNcDeck/legacy-migration.done');

  test('已有记号就直接返回，不碰旧容器', () async {
    marker().createSync(recursive: true);
    marker().writeAsStringSync('done\n');

    final done = await LegacyDataMigration(home: home.path).run();

    expect(done, isEmpty);
    // 旧容器目录连建都不该被建出来，更别说读。
    expect(
      Directory('${home.path}/Library/Containers').existsSync(),
      isFalse,
    );
  });

  test('当前位置已经有账号：落记号后返回，不碰旧容器', () async {
    final prefs = File('${home.path}/Library/Preferences/com.ianzhi.flutterNcDeck.plist');
    prefs.parent.createSync(recursive: true);
    final accounts = jsonEncode({
      'accounts': [
        {'id': 'https://a.example.com|bob', 'baseUrl': 'https://a.example.com'},
      ],
    });
    prefs.writeAsStringSync('''
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>flutter.nc_deck_settings_v3</key>
  <string>${const HtmlEscape().convert(accounts)}</string>
</dict>
</plist>
''');

    final done = await LegacyDataMigration(home: home.path).run();

    expect(done, isEmpty);
    expect(marker().existsSync(), isTrue);
  });
}
