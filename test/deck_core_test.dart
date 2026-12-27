// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/login_flow.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeBaseUrl', () {
    test('补全协议并去掉结尾斜杠', () {
      expect(DeckClientBase.normalizeBaseUrl('cloud.example.com/'),
          'https://cloud.example.com');
    });

    test('粘贴 deck 应用地址也能收拢到根地址', () {
      expect(
        DeckClientBase.normalizeBaseUrl(
            'https://cloud.example.com/index.php/apps/deck/#/board/1'),
        'https://cloud.example.com',
      );
      expect(DeckClientBase.normalizeBaseUrl('https://cloud.example.com/nextcloud/'),
          'https://cloud.example.com/nextcloud');
    });
  });

  group('Deck 三层结构解析', () {
    DeckBoard boardFixture() => DeckBoard.fromJson({
          'id': 3,
          'title': '亚马逊运营',
          'color': '0082C9',
          'labels': [
            {'id': 1, 'title': '新品', 'color': 'FF7A00'},
            {'id': 2, 'title': '补货', 'color': '31CC7C'},
          ],
          'stacks': [
            {'id': 13, 'title': '已完成', 'order': 3, 'cards': []},
            {
              'id': 11,
              'title': '待办',
              'order': 1,
              'cards': [
                {
                  'id': 101,
                  'stackId': 11,
                  'title': '改 A+ 首屏',
                  'description': '先看差评',
                  'lastModified': 1700000000,
                  'order': 2,
                  'duedate': '2026-12-18T00:00:00+00:00',
                  'archived': false,
                  'labels': [
                    {'id': 1, 'title': '新品', 'color': 'FF7A00'},
                  ],
                  'commentsCount': 2,
                  'attachmentCount': 1,
                },
                {
                  'id': 102,
                  'stackId': 11,
                  'title': '旧卡片',
                  'archived': true,
                  'lastModified': 1700000001,
                  'order': 1,
                },
              ],
            },
            {
              'id': 12,
              'title': '进行中',
              'order': 2,
              'archived': true,
              'cards': [],
            },
          ],
        });

    test('board -> stacks -> cards', () {
      final board = boardFixture();
      expect(board.title, '亚马逊运营');
      expect(board.labels.length, 2);

      final stack = board.stackById(11)!;
      expect(stack.cards.length, 2);
      // activeCards 过滤归档并按 order 排序
      expect(stack.activeCards.map((c) => c.id), [101]);

      final card = stack.cards.firstWhere((c) => c.id == 101);
      expect(card.stackId, 11);
      expect(card.description, '先看差评');
      expect(card.dueDate, isNotNull);
      expect(card.labels.single.title, '新品');
      expect(card.commentCount, 2);
      expect(card.attachmentCount, 1);
    });

    test('归档的列不算进 activeStacks，列按 order 排序', () {
      final board = boardFixture();
      expect(board.activeStacks.map((s) => s.id), [11, 13]);
      expect(board.activeCardCount, 1);
    });
  });

  group('应用身份', () {
    test('请求头带应用名 UA（Nextcloud 用它当应用密码的名字）', () {
      final dio = Dio();
      DeckClient(
        baseUrl: 'https://pan.example.com',
        username: 'u',
        appPassword: 'p',
        dio: dio,
      );
      expect(dio.options.headers['User-Agent'], appUserAgent);
      expect(appUserAgent.contains(appName), isTrue);
    });

    test('登录流程也带同一个 UA（授权页显示这个名字）', () {
      final dio = Dio();
      NextcloudLoginFlow(serverUrl: 'https://pan.example.com', dio: dio);
      expect(dio.options.headers['User-Agent'], appUserAgent);
    });

    test('窗口标题用产品名拼', () {
      expect(windowTitleFor('看板 A', 3), '$appName · 看板 A · 3 张卡片');
    });
  });

  group('DeckCard 写回', () {
    test('toWriteBody 必须带 lastModified，并回传标签 id', () {
      final card = DeckCard.fromJson({
        'id': 7,
        'stackId': 2,
        'title': '投新品',
        'type': 'plain',
        'order': 3,
        'lastModified': 1699999999,
        'labels': [
          {'id': 5, 'title': '广告', 'color': 'FF7A00'},
        ],
      });
      final body = card.toWriteBody();
      expect(body['lastModified'], 1699999999);
      expect(body['stackId'], 2);
      expect(body['archived'], false);
      expect(body['duedate'], isNull);
      expect(body['labels'], [5]);
    });

    test('改标题/描述不会丢字段', () {
      final card = DeckCard.fromJson({
        'id': 1,
        'stackId': 1,
        'title': 'x',
        'description': 'd',
        'lastModified': 42,
      });
      final updated = card.copyWith(title: 'y', description: 'e');
      expect(updated.title, 'y');
      expect(updated.description, 'e');
      expect(updated.toWriteBody()['lastModified'], 42);
      expect(updated.id, card.id);
    });

    test('toWriteBody 必须带 owner（Deck 更新接口缺了直接 400）', () {
      final card = DeckCard.fromJson({
        'id': 8,
        'stackId': 2,
        'title': '测试',
        'owner': {'primaryKey': 'ianzhi', 'uid': 'ianzhi'},
      });
      expect(card.owner, 'ianzhi');
      expect(card.toWriteBody()['owner'], 'ianzhi');
      // 老缓存里没有 owner 时用登录账号兜底。
      final legacy = DeckCard.fromJson({'id': 9, 'stackId': 1, 'title': 'x'});
      expect(legacy.owner, '');
      expect(legacy.toWriteBody(ownerFallback: 'ianzhi')['owner'], 'ianzhi');
    });

    test('清除到期日会写 null', () {
      final card = DeckCard.fromJson({
        'id': 2,
        'stackId': 1,
        'title': 'z',
        'duedate': '2026-01-02T00:00:00+00:00',
      });
      final cleared = card.copyWith(clearDueDate: true);
      expect(cleared.toWriteBody()['duedate'], isNull);
    });
  });
}
