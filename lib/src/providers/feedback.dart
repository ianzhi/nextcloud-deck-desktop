// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/app_feedback.dart';
import 'package:flutter_nc_deck/src/state/feedback_center.dart';

/// 顶部居中提示。全应用只有这一个出口，界面通过 `context.toast(...)` 用它。
final feedbackProvider =
    StateNotifierProvider<FeedbackCenter, AppToast?>((ref) => FeedbackCenter());
