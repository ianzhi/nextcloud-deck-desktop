// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/app_feedback.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/feedback_center.dart';

/// 界面里所有「弹个提示」都走这里，不再各自 ScaffoldMessenger.showSnackBar。
///
/// 三个语气给三种图标，调用方只需要说清「这是不是失败」。
/// 手里暂时没有可用的 BuildContext（比如已经跨了 await）时，先取出这个再用，
/// 别把 context 带过异步间隙。
FeedbackCenter feedbackOf(BuildContext context) =>
    ProviderScope.containerOf(context, listen: false).read(
          feedbackProvider.notifier,
        );

extension AppFeedbackContext on BuildContext {
  FeedbackCenter get _feedback => feedbackOf(this);

  /// 中性提示：已复制、已切换。
  void toast(String text, {String detail = ''}) =>
      _feedback.show(text, detail: detail);

  /// 成功提示：已保存、已恢复。
  void toastSuccess(String text, {String detail = ''}) => _feedback.show(
        text,
        detail: detail,
        tone: FeedbackTone.success,
      );

  /// 失败提示：留得久一点，detail 放原因。
  void toastError(String text, {String detail = ''}) => _feedback.show(
        text,
        detail: detail,
        tone: FeedbackTone.error,
      );
}
