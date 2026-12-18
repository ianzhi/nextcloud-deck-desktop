// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('deck_file：data 是文件名字符串，大小/类型在 extendedData', () {
    // 这段是真实服务器上传后返回的原文，别改成"更规范"的假数据。
    final a = DeckAttachment.fromJson({
      'id': 1,
      'cardId': 6,
      'type': 'deck_file',
      'data': 'deck-att-test.txt',
      'lastModified': 1797532479,
      'createdAt': 1797532479,
      'createdBy': 'ianzhi',
      'deletedAt': 0,
      'extendedData': {
        'filesize': 21,
        'mimetype': 'text/plain',
        'info': {
          'dirname': '.',
          'basename': 'deck-att-test.txt',
          'extension': 'txt',
          'filename': 'deck-att-test',
        },
        'attachmentCreator': {'displayName': 'ianzhi', 'id': 'ianzhi'},
      },
    });
    expect(a.fileName, 'deck-att-test.txt');
    expect(a.size, 21);
    expect(a.mimeType, 'text/plain');
    expect(a.createdBy, 'ianzhi');
    expect(a.createdAt, isNotNull);
    expect(a.isImage, isFalse);
  });

  test('网盘文件：data 是对象，带 filename / path', () {
    final a = DeckAttachment.fromJson({
      'id': 7,
      'cardId': 4,
      'type': 'file',
      'data': {'filename': '方案.pdf', 'path': '文档/方案.pdf'},
      'extendedData': {'filesize': 2048, 'mimetype': 'application/pdf'},
    });
    expect(a.fileName, '方案.pdf');
    expect(a.path, '文档/方案.pdf');
    expect(a.size, 2048);
  });

  test('软删除的附件（deletedAt 有值）要滤掉，别显示在界面上', () {
    final live = DeckAttachment.fromJson({
      'id': 3,
      'cardId': 6,
      'type': 'deck_file',
      'data': 'a.txt',
      'deletedAt': 0,
    });
    expect(live.isDeleted, isFalse);
    final gone = DeckAttachment.fromJson({
      'id': 4,
      'cardId': 6,
      'type': 'deck_file',
      'data': 'b.txt',
      'deletedAt': 1797532978,
    });
    expect(gone.isDeleted, isTrue);
    final card = DeckCard.fromJson({
      'id': 6,
      'stackId': 1,
      'title': 't',
      'attachments': [
        {'id': 3, 'type': 'deck_file', 'data': 'a.txt', 'deletedAt': 0},
        {'id': 4, 'type': 'deck_file', 'data': 'b.txt', 'deletedAt': 1797532978},
      ],
    });
    expect(card.attachments.map((a) => a.fileName), ['a.txt']);
  });

  test('卡片里的 attachments 会被解析出来并跟着缓存往返', () {
    final card = DeckCard.fromJson({
      'id': 6,
      'stackId': 1,
      'title': 't',
      'attachments': [
        {
          'id': 2,
          'cardId': 6,
          'type': 'deck_file',
          'data': 'a.png',
          'extendedData': {'filesize': 10, 'mimetype': 'image/png'},
        },
      ],
      'attachmentCount': 1,
    });
    expect(card.attachments.single.fileName, 'a.png');
    expect(card.attachments.single.isImage, isTrue);
    final back = DeckCard.fromJson(card.toJson());
    expect(back.attachments.single.fileName, 'a.png');
  });
}
