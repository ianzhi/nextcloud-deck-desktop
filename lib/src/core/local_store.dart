// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// 缓存里的一个看板 + 它是什么时候从服务器拉下来的。
class CachedBoard {
  const CachedBoard({required this.board, required this.fetchedAt});

  final DeckBoard board;
  final DateTime fetchedAt;
}

/// 缓存里的看板清单。
class CachedBoards {
  const CachedBoards({required this.boards, required this.fetchedAt});

  final List<DeckBoard> boards;
  final DateTime fetchedAt;
}

/// 缓存里某张卡片的评论。
class CachedComments {
  const CachedComments({required this.comments, required this.fetchedAt});

  final List<DeckComment> comments;
  final DateTime fetchedAt;
}

/// 一条离线写操作。
///
/// 直接按 HTTP 语义存（method + path + body），因为 Deck 的所有写操作最终
/// 都是一次 REST 调用；重放就是原样再发一次，不需要为每种操作写一遍逻辑。
class PendingOp {
  const PendingOp({
    required this.method,
    required this.path,
    this.body,
    required this.createdAt,
    this.localId,
    this.ocs = false,
    this.legacy = false,
  });

  final String method;
  final String path;
  final Map<String, dynamic>? body;
  final DateTime createdAt;

  /// 离线新建的卡片/列用负数临时 id；这里记着它是谁，
  /// 这样同一条还没同步的新建之后又被改名、移动、删除时，可以直接改这条
  /// 请求，而不是往队列里塞一条指向临时 id 的死请求。
  final int? localId;

  /// 这条请求要不要走 OCS 前缀（评论、附件 OCS 版都在 `/ocs/v2.php/...` 下）。
  final bool ocs;

  /// 走 Deck 那组不带 `api/v1.0` 的老路由（列的排序在其下）。
  final bool legacy;

  Map<String, dynamic> toJson() => {
        'method': method,
        'path': path,
        'body': body,
        'createdAt': createdAt.toIso8601String(),
        if (localId != null) 'localId': localId,
        if (ocs) 'ocs': true,
        if (legacy) 'legacy': true,
      };

  factory PendingOp.fromJson(Map<String, dynamic> json) => PendingOp(
        method: json['method'] as String? ?? 'POST',
        path: json['path'] as String? ?? '',
        body: json['body'] is Map
            ? Map<String, dynamic>.from(json['body'] as Map)
            : null,
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '') ??
                DateTime.now(),
        localId: (json['localId'] as num?)?.toInt(),
        ocs: json['ocs'] == true,
        legacy: json['legacy'] == true,
      );

  PendingOp copyWith({
    String? path,
    Map<String, dynamic>? body,
  }) =>
      PendingOp(
        method: method,
        path: path ?? this.path,
        body: body ?? this.body,
        createdAt: createdAt,
        localId: localId,
        ocs: ocs,
        legacy: legacy,
      );

  /// 给用户看的描述，例如「新建卡片」。
  String get describe {
    if (path.endsWith('/comments')) {
      return method == 'POST' ? '发表评论' : '评论操作';
    }
    if (path.contains('/cards')) {
      if (method == 'POST') return '新建卡片';
      if (method == 'PUT') return '更新卡片';
      if (method == 'DELETE') return '删除卡片';
    }
    if (path.contains('/stacks')) {
      if (method == 'POST') return '新建列';
      if (method == 'PUT') return '更新列';
      if (method == 'DELETE') return '删除列';
    }
    if (path.contains('/boards')) {
      if (method == 'POST') return '新建看板';
      if (method == 'PUT') return '更新看板';
      if (method == 'DELETE') return '删除看板';
    }
    return '$method $path';
  }
}

/// 单账号的本地存储：看板缓存 + 离线操作队列。
///
/// 落盘位置：`<Application Support>/deck-cache/<account>/`，一个账号一个
/// 目录（同一台机器上多账号、多服务器之间互不干扰）。缓存只是**副本**，
/// 删除它不会丢任何服务器数据，所以坏文件直接忽略即可。
class LocalStore {
  LocalStore({required this.accountId, Directory? root}) : _root = root;

  final String accountId;
  Directory? _root;

  static String _safeName(String id) =>
      id.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  Future<Directory> _dir() async {
    if (_root != null) return _root!;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/deck-cache/${_safeName(accountId)}');
    await dir.create(recursive: true);
    _root = dir;
    return dir;
  }

  Future<File> _file(String name) async => File('${(await _dir()).path}/$name');

  Future<Map<String, dynamic>?> _readJson(File file) async {
    try {
      if (!await file.exists()) return null;
      final text = await file.readAsString();
      if (text.trim().isEmpty) return null;
      final decoded = jsonDecode(text);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      // 半个文件、版本不一致、磁盘坏了：一律当作没有缓存。
      return null;
    }
  }

  /// 先写临时文件再 rename，避免写到一半退出把缓存写坏。
  Future<void> _writeJson(File file, Map<String, dynamic> data) async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename(file.path);
  }

  // --- 看板清单 ---

  Future<CachedBoards?> readBoards() async {
    final json = await _readJson(await _file('boards.json'));
    if (json == null) return null;
    final raw = json['boards'];
    if (raw is! List) return null;
    return CachedBoards(
      boards: raw
          .whereType<Map>()
          .map((e) => DeckBoard.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      fetchedAt: DateTime.tryParse(json['fetchedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Future<void> writeBoards(List<DeckBoard> boards) async {
    await _writeJson(await _file('boards.json'), {
      'fetchedAt': DateTime.now().toIso8601String(),
      'boards': boards.map((b) => b.toJson()).toList(),
    });
  }

  // --- 单个看板详情 ---

  Future<CachedBoard?> readBoard(int boardId) async {
    final json = await _readJson(await _file('board-$boardId.json'));
    if (json == null || json['board'] is! Map) return null;
    return CachedBoard(
      board: DeckBoard.fromJson(
        Map<String, dynamic>.from(json['board'] as Map),
      ),
      fetchedAt: DateTime.tryParse(json['fetchedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Future<void> writeBoard(DeckBoard board) async {
    await _writeJson(await _file('board-${board.id}.json'), {
      'fetchedAt': DateTime.now().toIso8601String(),
      'board': board.toJson(),
    });
  }

  Future<void> deleteBoard(int boardId) async {
    final file = await _file('board-$boardId.json');
    if (await file.exists()) await file.delete();
  }

  // --- 卡片评论 ---

  Future<CachedComments?> readComments(int cardId) async {
    final json = await _readJson(await _file('comments-$cardId.json'));
    final raw = json?['comments'];
    if (raw is! List) return null;
    return CachedComments(
      comments: raw
          .whereType<Map>()
          .map((e) => DeckComment.fromJson(
                Map<String, dynamic>.from(e),
                cardId: cardId,
              ))
          .toList(),
      fetchedAt: DateTime.tryParse(json?['fetchedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Future<void> writeComments(int cardId, List<DeckComment> comments) async {
    await _writeJson(await _file('comments-$cardId.json'), {
      'fetchedAt': DateTime.now().toIso8601String(),
      'comments': comments.map((c) => c.toJson()).toList(),
    });
  }

  // --- 离线操作队列 ---

  Future<List<PendingOp>> readQueue() async {
    final json = await _readJson(await _file('queue.json'));
    final raw = json?['ops'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => PendingOp.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> writeQueue(List<PendingOp> ops) async {
    await _writeJson(await _file('queue.json'), {
      'ops': ops.map((o) => o.toJson()).toList(),
    });
  }

  Future<int> enqueue(PendingOp op) async {
    // readQueue 空的时候返回的是 const []，要拷一份可变的。
    final ops = [...await readQueue()];
    ops.add(op);
    await writeQueue(ops);
    return ops.length;
  }

  /// 找到「离线新建了某个临时对象」的那条排队请求。
  Future<PendingOp?> findQueuedCreate(int localId) async {
    final ops = await readQueue();
    for (final op in ops) {
      if (op.localId == localId) return op;
    }
    return null;
  }

  /// 还没推上去的新建又被改了：直接改那条 POST，而不是再排一条指向临时 id 的请求。
  Future<void> updateQueuedCreate(
    int localId, {
    String? path,
    Map<String, dynamic>? body,
  }) async {
    final ops = [...await readQueue()];
    var changed = false;
    for (var i = 0; i < ops.length; i++) {
      if (ops[i].localId == localId) {
        ops[i] = ops[i].copyWith(path: path, body: body);
        changed = true;
      }
    }
    if (changed) await writeQueue(ops);
  }

  /// 还没推上去的新建又被删了：把那条 POST 撤掉即可，服务器上从没存在过。
  Future<void> dropQueuedCreate(int localId) async {
    final ops = await readQueue();
    final next = ops.where((o) => o.localId != localId).toList();
    if (next.length != ops.length) await writeQueue(next);
  }

  Future<void> clearQueue() async {
    final file = await _file('queue.json');
    if (await file.exists()) await file.delete();
  }

  /// 切账号 / 退出登录时清干净这个账号的副本。
  Future<void> wipe() async {
    final dir = await _dir();
    if (await dir.exists()) await dir.delete(recursive: true);
    _root = null;
  }
}
