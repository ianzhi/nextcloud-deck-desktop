// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('应用里报的版本号与 pubspec.yaml 一致', () {
    final pubspec = File('pubspec.yaml').readAsLinesSync();
    final line = pubspec.firstWhere((l) => l.startsWith('version:'));
    // `version: 0.2.2+4` → 0.2.2，构建号不进「关于」页。
    final version = line.split(':')[1].trim().split('+').first;
    expect(appVersion, version);
  });

  test('User-Agent 带产品名、版本号和当前平台', () {
    expect(appUserAgent, startsWith('$appName/$appVersion ('));
    expect(appUserAgent, contains(Platform.operatingSystem));
  });
}
