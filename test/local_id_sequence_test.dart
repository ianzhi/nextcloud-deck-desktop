// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('deck-local-id-');
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('本地 id 为连续递减负数，且重开库后继续递增', () async {
    Future<LocalStore> open() async =>
        LocalStore(accountId: 'local:test', root: dir);

    final store = await open();
    expect(await store.nextLocalId(), -1);
    expect(await store.nextLocalId(), -2);
    expect(await store.nextLocalId(), -3);
    await store.close();

    // 模拟重启：序列存在 meta 表里，不能从头再来，否则会和已有对象撞 id。
    final reopened = await open();
    expect(await reopened.nextLocalId(), -4);
    await reopened.close();
  });
}
