// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../deck_client.dart';

mixin DeckAclApi on DeckClientBase {
  // -------------------------------------------------------------- 成员与权限

  /// 分享候选：Deck 的 ACL 与文件分享共用身份体系，所以先走 sharees 检索。
  ///
  /// `itemType=file&shareType=0` 是 Deck 自己的用法（它借用文件分享的搜索），
  /// 返回 users / groups / circles 三段候选。
  Future<List<DeckSharee>> searchSharees(String term) async {
    // 这个路由不在 deck 应用下，_url 的前缀拼不上，所以自己带完整地址。
    final res = await _guard(
      () => _dio.get<dynamic>(
        '$baseUrl/ocs/v2.php/apps/files_sharing/api/v1/sharees',
        queryParameters: {
          'format': 'json',
          'itemType': 'file',
          'shareType': 0,
          'search': term,
        },
      ),
      path: '/sharees',
      ocs: true,
    );
    final map = DeckClientBase._asMap(_unwrapOcs(res.data));
    List<DeckSharee> pick(String key, DeckAclType type) => DeckClientBase._asList(map[key])
        .whereType<Map>()
        .map((e) =>
            DeckSharee.fromJson(Map<String, dynamic>.from(e), type))
        .where((s) => s.value.isNotEmpty)
        .toList();
    return [
      ...pick('users', DeckAclType.user),
      ...pick('groups', DeckAclType.group),
      ...pick('circles', DeckAclType.circle),
    ];
  }

  /// 增删改 ACL 的响应都是「这块板的完整 ACL 数组」，直接整体替换本地那份。
  List<DeckAcl> _parseAcl(dynamic data) => DeckClientBase._asList(_unwrapOcs(data))
      .whereType<Map>()
      .map((e) => DeckAcl.fromJson(Map<String, dynamic>.from(e)))
      .where((a) => a.participantUid.isNotEmpty)
      .toList();

  Future<List<DeckAcl>> addBoardAcl({
    required int boardId,
    required DeckAclType type,
    required String participant,
    bool permissionEdit = true,
    bool permissionShare = false,
    bool permissionManage = false,
  }) async =>
      _parseAcl(await _post('/boards/$boardId/acl', body: {
        'type': type.code,
        'participant': participant,
        'permissionEdit': permissionEdit,
        'permissionShare': permissionShare,
        'permissionManage': permissionManage,
      }));

  Future<List<DeckAcl>> updateBoardAcl({
    required int boardId,
    required int aclId,
    required bool permissionEdit,
    bool permissionShare = false,
    bool permissionManage = false,
  }) async =>
      _parseAcl(await _put('/boards/$boardId/acl/$aclId', body: {
        'permissionEdit': permissionEdit,
        'permissionShare': permissionShare,
        'permissionManage': permissionManage,
      }));

  Future<List<DeckAcl>> deleteBoardAcl({
    required int boardId,
    required int aclId,
  }) async {
    // 删除也要读响应（服务端回的是剩余 ACL 数组），走 _delete 拿不到 body。
    final res = await _guard(
      () => _dio.delete<dynamic>(_url('/boards/$boardId/acl/$aclId')),
      path: '/boards/$boardId/acl/$aclId',
      method: 'DELETE',
    );
    return _parseAcl(res.data);
  }
}
