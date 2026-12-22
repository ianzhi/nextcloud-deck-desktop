// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/feedback.dart';
import 'package:flutter_test/flutter_test.dart';

/// 反馈链接：标题取第一行、正文带环境信息、并且**不带**任何私有信息。
void main() {
  const env = (
    locale: 'zh-CN',
    theme: 'dark · blue',
    platform: 'android',
    osVersion: 'Android 13',
  );

  test('标题取正文的第一个非空行', () {
    expect(feedbackTitleOf('\n\n  附件上传没反应 \n第二行'), '附件上传没反应');
  });

  test('正文特别长时标题截到 80 字并加省略号', () {
    final long = '很长的标题' * 40;
    final title = feedbackTitleOf(long);
    expect(title.length, 81);
    expect(title.endsWith('…'), isTrue);
  });

  test('正文里是用户写的内容加环境信息', () {
    final body = feedbackBody(
      text: '拖到第二列会弹回原位',
      locale: env.locale,
      theme: env.theme,
      platform: env.platform,
      osVersion: env.osVersion,
    );
    expect(body.startsWith('拖到第二列会弹回原位'), isTrue);
    expect(body, contains('### 运行环境'));
    expect(body, contains('Deck Desktop'));
    expect(body, contains('android'));
    expect(body, contains('zh-CN'));
    expect(body, contains('dark · blue'));
  });

  test('链接指向仓库的新建 issue 页，标题与正文都在 query 里', () {
    final uri = feedbackIssueUri(
      text: '希望支持按标签筛选',
      locale: env.locale,
      theme: env.theme,
      platform: env.platform,
      osVersion: env.osVersion,
    );
    expect(uri.host, 'github.com');
    expect(uri.path, '/ianzhi/nextcloud-deck-desktop/issues/new');
    expect(uri.queryParameters['labels'], 'feedback');
    expect(uri.queryParameters['title'], '希望支持按标签筛选');
    expect(uri.queryParameters['body'], contains('希望支持按标签筛选'));
    // 不经过 issue form：form 不认预填正文。
    expect(uri.queryParameters.containsKey('template'), isFalse);
  });

  test('自动附带的信息里不含服务器地址与账号', () {
    final uri = feedbackIssueUri(
      text: '随便写点',
      locale: env.locale,
      theme: env.theme,
      platform: env.platform,
      osVersion: env.osVersion,
    );
    final body = uri.queryParameters['body']!;
    expect(body, isNot(contains('https://')));
    expect(body, isNot(contains('ianzhi@')));
    expect(body, isNot(contains('app-password')));
  });
}
