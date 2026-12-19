// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('应用名在所有平台都叫 Deck Desktop', () {
    expect(appName, 'Deck Desktop');
  });
}
