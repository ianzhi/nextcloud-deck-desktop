// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// `GET /boards/{id}` 的 owner / permissions / acl / users / settings 段。
/// 服务端版本之间字段名与类型差异很大，所以这里主打「缺字段不炸、类型能认」。
void main() {
  Map<String, dynamic> boardJson() => {
        'id': 7,
        'title': 'Sprint',
        'owner': {'uid': 'admin', 'displayname': 'Administrator'},
        'permissions': {
          'PERMISSION_READ': true,
          'PERMISSION_EDIT': true,
          'PERMISSION_MANAGE': true,
          'PERMISSION_SHARE': false,
        },
        'acl': [
          {
            'id': 1,
            'type': 0,
            'boardId': 7,
            'permissionEdit': true,
            'permissionShare': false,
            'permissionManage': false,
            'owner': false,
            'participant': {'uid': 'bob', 'displayname': 'Bob'},
          },
          {
            'id': 2,
            'type': 1,
            'permissionEdit': false,
            'permissionShare': true,
            'permissionManage': true,
            'owner': true,
            'participant': {'uid': 'team', 'displayname': 'Team'},
          },
        ],
        'users': [
          {'uid': 'bob', 'displayname': 'Bob'},
          {'uid': 'admin', 'displayname': 'Administrator'},
        ],
        'settings': {'notify-due': 'assigned', 'calendar': true},
        'labels': [
          {'id': 3, 'title': 'Bug', 'color': 'FF7A66'},
        ],
        'stacks': [],
      };

  test('解析看板 owner / permissions / acl / members / settings', () {
    final board = DeckBoard.fromJson(boardJson());

    expect(board.ownerUid, 'admin');
    expect(board.permissions.read, isTrue);
    expect(board.permissions.edit, isTrue);
    expect(board.permissions.manage, isTrue);
    expect(board.permissions.share, isFalse);
    expect(board.canManage, isTrue);
    expect(board.canShare, isFalse);

    expect(board.acl, hasLength(2));
    expect(board.acl.first.participantUid, 'bob');
    expect(board.acl.first.displayName, 'Bob');
    expect(board.acl.first.type, DeckAclType.user);
    expect(board.acl.first.permissionEdit, isTrue);
    expect(board.acl.last.type, DeckAclType.group);
    expect(board.acl.last.isOwner, isTrue);
    expect(board.acl.last.permissionManage, isTrue);

    expect(board.members.map((m) => m.uid), ['bob', 'admin']);
    expect(board.settings.notifyDue, 'assigned');
    expect(board.settings.calendar, isTrue);
    expect(board.settings.cardIdBadge, isFalse);
  });

  test('老服务端没有这些段时给安全默认值', () {
    final board = DeckBoard.fromJson({'id': 1, 'title': 'Old'});

    expect(board.ownerUid, '');
    expect(board.permissions.manage, isFalse);
    expect(board.canManage, isFalse);
    expect(board.acl, isEmpty);
    expect(board.members, isEmpty);
    expect(board.settings.notifyDue, 'off');
    expect(board.settings.calendar, isFalse);
  });

  test('type 与布尔字段认字符串/整数写法，非法 type 回落到用户', () {
    final user = DeckAcl.fromJson({
      'id': '9',
      'type': '7',
      'permissionEdit': '1',
      'permissionShare': '0',
      'participant': {'uid': 'bob'},
    });
    expect(user.id, 9);
    expect(user.type, DeckAclType.circle);
    expect(user.permissionEdit, isTrue);
    expect(user.permissionShare, isFalse);
    // 没给 displayname 时用 uid 兜底，界面不会出现空名字。
    expect(user.displayName, 'bob');

    final weird = DeckAcl.fromJson({'id': 1, 'type': 42, 'participant': 'carol'});
    expect(weird.type, DeckAclType.user);
    expect(weird.participantUid, 'carol');
  });

  test('notify-due 只认三态，其它值当 off', () {
    expect(
        DeckBoardSettings.fromJson({'notify-due': 'ALL'}).notifyDue, 'all');
    expect(DeckBoardSettings.fromJson({'notify-due': 'all_users'}).notifyDue,
        'off');
    expect(DeckBoardSettings.fromJson({}).notifyDue, 'off');
  });

  test('toJson 往返不丢权限、ACL、成员与设置', () {
    final board = DeckBoard.fromJson(boardJson());
    final again = DeckBoard.fromJson(board.toJson());

    expect(again.ownerUid, board.ownerUid);
    expect(again.permissions.toJson(), board.permissions.toJson());
    expect(again.acl.map((a) => a.toJson()), board.acl.map((a) => a.toJson()));
    expect(again.members.map((m) => m.toJson()),
        board.members.map((m) => m.toJson()));
    expect(again.settings.toJson(), board.settings.toJson());
  });
}
