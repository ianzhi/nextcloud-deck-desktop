// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:flutter_nc_deck/src/core/deck_client.dart';

/// 看板会话：打开看板时登记、隔一会儿续期、离开时关掉。
///
/// Deck 服务端用这个记录「谁正在看哪块板」（网页端的在线成员就是靠它）。
/// 它纯属锦上添花：任何一步失败都不该打扰用户，所以这里的异常一律吞掉，
/// 断网时也不进离线队列——会话是短命的，攒着补发没有意义。
class BoardSession {
  BoardSession({
    required this.client,
    required this.boardId,
    this.interval = const Duration(minutes: 4),
  });

  final DeckClient client;
  final int boardId;

  /// 续期间隔。服务端把超过十来分钟没续的会话当作已离开，4 分钟足够稳。
  final Duration interval;

  String? _token;
  Timer? _timer;
  bool _stopped = false;

  /// 当前会话 token，测试和界面用来判断登记有没有成功。
  String? get token => _token;

  Future<void> start() async {
    await _open();
    if (_stopped || _token == null) return;
    _timer = Timer.periodic(interval, (_) => unawaited(_renew()));
  }

  Future<void> _open() async {
    try {
      _token = await client.createBoardSession(boardId);
    } catch (_) {
      // 老服务器 / 断网 / 没权限：都不影响看板本身，安静忽略。
      _token = null;
    }
  }

  Future<void> _renew() async {
    if (_stopped) return;
    final token = _token;
    if (token == null) {
      // 一开始没登记成功（比如刚才是断网），续期时再试一次。
      await _open();
      return;
    }
    try {
      await client.syncBoardSession(boardId: boardId, token: token);
    } on DeckException {
      // 404 表示 token 过期或被服务端清掉了，重新建一个。
      _token = null;
      await _open();
    } catch (_) {
      // 断网：等下一个周期。
    }
  }

  /// 关掉会话。幂等，重复调用没关系。
  Future<void> close() async {
    if (_stopped) return;
    _stopped = true;
    _timer?.cancel();
    _timer = null;
    final token = _token;
    _token = null;
    if (token == null) return;
    try {
      await client.closeBoardSession(boardId: boardId, token: token);
    } catch (_) {
      // 关不掉也无所谓，服务端会自己超时。
    }
  }
}
