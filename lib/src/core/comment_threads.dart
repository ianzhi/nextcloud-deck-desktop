// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';

/// 评论分页合并：第 1 页（provider 给的，最新的）+ 之后翻出来的更早几页。
///
/// 规则：
/// - 按 id 去重，第 1 页那份为准（它刚刷新过，内容最新）；
/// - 统一按创建时间从早到晚排，服务端翻页顺序不必依赖，最新的那条永远在
///   输入框上方；
/// - 没拿到 createdAt 的按最早处理，避免把老数据顶到最上面。
List<DeckComment> mergeCommentPages(
  Iterable<DeckComment> firstPage,
  Iterable<DeckComment> olderPages,
) {
  final seen = <int>{};
  final merged = <DeckComment>[];
  for (final comment in firstPage) {
    if (seen.add(comment.id)) merged.add(comment);
  }
  for (final comment in olderPages) {
    if (seen.add(comment.id)) merged.add(comment);
  }
  merged.sort((a, b) {
    final at = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final bt = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final cmp = at.compareTo(bt);
    return cmp != 0 ? cmp : a.id.compareTo(b.id);
  });
  return merged;
}

/// 评论线程：顶级评论，以及每条顶级评论下面的回复。
class CommentThreads {
  const CommentThreads(this.top, this.replies);

  final List<DeckComment> top;
  final Map<int, List<DeckComment>> replies;

  bool get isEmpty => top.isEmpty;
}

/// 按 `parentId` 把评论分成「顶级 + 回复」。
///
/// 父评论还没翻到（或者已被删）的回复先当顶级显示，否则一张 120 条评论的
/// 卡翻到第二页会凭空少掉一批回复。
CommentThreads groupComments(List<DeckComment> comments) {
  final ids = <int>{for (final c in comments) c.id};
  final top = <DeckComment>[];
  final replies = <int, List<DeckComment>>{};
  for (final comment in comments) {
    if (comment.parentId == 0 || !ids.contains(comment.parentId)) {
      top.add(comment);
    } else {
      replies.putIfAbsent(comment.parentId, () => []).add(comment);
    }
  }
  return CommentThreads(top, replies);
}

/// 能不能编辑：[uid] 只能改自己发的，服务端也只让作者改（别人 403）；
/// 还没推上去的本地评论（id 为负）不提供编辑，直接重写更省事。
bool canEditComment(DeckComment comment, String uid) =>
    !comment.pending &&
    uid.isNotEmpty &&
    comment.actorId.isNotEmpty &&
    comment.actorId == uid;
