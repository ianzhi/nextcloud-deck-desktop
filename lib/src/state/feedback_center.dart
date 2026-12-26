// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/app_feedback.dart';

/// 提示的唯一出口：一次只挂一条，新的顶掉旧的。
///
/// 为什么不排队：连续两次保存成功，排队会让用户盯着一条已经过时的
/// 「已保存」等两秒。提示的价值在「刚发生的那件事」，旧的可以直接扔。
class FeedbackCenter extends StateNotifier<AppToast?> {
  FeedbackCenter() : super(null);

  int _seq = 0;
  Timer? _timer;

  int show(
    String text, {
    String detail = '',
    FeedbackTone tone = FeedbackTone.info,
  }) {
    final id = ++_seq;
    _timer?.cancel();
    if (!mounted) return id;
    state = AppToast(id: id, text: text, detail: detail, tone: tone);
    _timer = Timer(state!.ttl, () {
      if (!mounted) return;
      if (state?.id == id) state = null;
    });
    return id;
  }

  void dismiss([int? id]) {
    _timer?.cancel();
    if (!mounted) return;
    if (id != null && state?.id != id) return;
    state = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
