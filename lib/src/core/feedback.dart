// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 应用内反馈：不自己搭服务端，直接落到仓库的 GitHub issue。
///
/// 手机端和桌面端走同一条路——用户写一段话，点提交就把浏览器拉到
/// `/issues/new`，正文已经填好。这样不需要在客户端里塞 token，也不会
/// 因为「反馈服务器」挂掉而丢东西；代价是提交需要 GitHub 账号，
/// 所以还留了「复制内容」这个兜底。
library;

import 'dart:io';
import 'package:flutter_nc_deck/src/core/app_identity.dart';

/// 已有反馈列表：按 label 过滤，用户提之前可以先看看有没有重复。
Uri feedbackIssuesUri() => Uri.https(
      'github.com',
      '/ianzhi/nextcloud-deck-desktop/issues',
      {'q': 'is:issue label:feedback'},
    );

/// 仓库首页（关于页里那个「GitHub」格子用的是同一个地址）。
Uri feedbackRepoUri() => Uri.parse(appRepoUrl);

/// 标题取正文第一行：GitHub 的标题栏装不下整段话，但第一行往往就是结论。
String feedbackTitleOf(String text) {
  for (final line in text.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    return trimmed.length <= 80 ? trimmed : '${trimmed.substring(0, 80)}…';
  }
  return '反馈与建议';
}

/// 自动附带的环境信息。
///
/// 只放定位问题必需的：版本、平台、语言、主题。**不放**服务器地址、
/// 用户名、看板标题——这些是用户的私有信息，反馈是公开的 issue。
String feedbackEnvironment({
  required String locale,
  required String theme,
  String? platform,
  String? osVersion,
}) {
  final os = platform ?? Platform.operatingSystem;
  final version = osVersion ?? Platform.operatingSystemVersion;
  return [
    '- 客户端：$appName $appVersion',
    '- 平台：$os',
    '- 系统：$version',
    '- 界面语言：$locale',
    '- 主题：$theme',
  ].join('\n');
}

/// issue 正文：用户自己写的内容 + 一条分隔线 + 环境信息。
String feedbackBody({
  required String text,
  required String locale,
  required String theme,
  String? platform,
  String? osVersion,
}) {
  final body = text.trim();
  return [
    body,
    '',
    '---',
    '',
    '### 运行环境（应用自动填写）',
    '',
    feedbackEnvironment(
      locale: locale,
      theme: theme,
      platform: platform,
      osVersion: osVersion,
    ),
  ].join('\n');
}

/// 打开就是「新建 issue」页，标题和正文都预填好。
///
/// 故意不带 `template=`：带模板参数时 GitHub 会走 issue form，
/// 而 form 不认预填正文；直接给 title/body 才能把用户写的东西带过去。
Uri feedbackIssueUri({
  required String text,
  required String locale,
  required String theme,
  String? platform,
  String? osVersion,
}) =>
    Uri.https(
      'github.com',
      '/ianzhi/nextcloud-deck-desktop/issues/new',
      {
        'labels': 'feedback',
        'title': feedbackTitleOf(text),
        'body': feedbackBody(
          text: text,
          locale: locale,
          theme: theme,
          platform: platform,
          osVersion: osVersion,
        ),
      },
    );
