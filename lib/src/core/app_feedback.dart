// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 应用里两种临时反馈的定义，别的地方一律经由这两个通道，不再各自弹。
///
/// - **提示**（[AppToast]）：一次操作的即时结果——保存成功、复制成功、请求失败。
///   出现在窗口顶部正中，一条顶一条，不再像 Material 的 SnackBar 那样压在底部
///   遮住新加的卡片、也不跟底部的报警条、同步条抢位置。
/// - **通知**（见 `core/in_app_notice.dart`）：跟操作无关、值得看一眼才走的事，
///   比如「今天有 3 张到期」「有新版本」。出现在右上角，向上叠。
library;

/// 提示的语气，只影响图标和强调色，不影响文案。
enum FeedbackTone {
  /// 中性：已复制、已切换。
  info,

  /// 成功：已保存、已恢复。
  success,

  /// 失败：请求没成功、导出失败。
  error,
}

/// 一条提示。
class AppToast {
  const AppToast({
    required this.id,
    required this.text,
    this.detail = '',
    this.tone = FeedbackTone.info,
  });

  /// 本地自增，用来让动画知道「换了一条」。
  final int id;
  final String text;

  /// 第二行补充（比如失败原因）；空串不显示。
  final String detail;
  final FeedbackTone tone;

  /// 出错的提示留久一点：用户得有时间读完那句话。
  Duration get ttl => tone == FeedbackTone.error
      ? const Duration(milliseconds: 4200)
      : const Duration(milliseconds: 2600);
}
