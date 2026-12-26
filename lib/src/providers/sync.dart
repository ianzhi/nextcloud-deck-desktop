// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/state/sync_controller.dart';

/// 同步状态：离线与否、上次同步时间、还有几条写操作没发出去。
final syncControllerProvider = StateNotifierProvider<SyncController, SyncState>(
    (ref) => SyncController(ref));

/// 全局横幅提示（连接失败、冲突等）。
