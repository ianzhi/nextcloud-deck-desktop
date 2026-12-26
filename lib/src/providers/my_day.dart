// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/my_day.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';

/// 「我的一天」的数据：跨看板，所以不能只读当前看板。
///
/// 优先问服务器（每块看板一次详情请求，看板数量本来就不多），失败或没登录
/// 就退回本地缓存——这条视图宁可显示上次的数据，也不要白屏。
final myDayBoardsProvider = FutureProvider<List<DeckBoard>>((ref) async {
  final store = ref.watch(localStoreProvider);
  final client = ref.watch(deckClientProvider);

  Future<List<DeckBoard>> fromCache() async {
    if (store == null) return const [];
    final cached = await store.readBoards();
    final result = <DeckBoard>[];
    for (final entry in cached?.boards ?? const <DeckBoard>[]) {
      if (entry.archived) continue;
      final detail = await store.readBoard(entry.id);
      if (detail != null) result.add(detail.board);
    }
    return result;
  }

  if (client == null) return fromCache();

  try {
    // 304 说明清单没变：拿缓存里的那份当清单，别整页回退。
    List<DeckBoard> boards;
    try {
      boards = await client.fetchBoards();
    } on DeckNotModified {
      final cached = await store?.readBoards();
      if (cached == null || cached.boards.isEmpty) return await fromCache();
      boards = cached.boards;
    }
    final active = boards.where((b) => !b.archived).toList();
    final details = await Future.wait(active.map((board) async {
      try {
        return await client.fetchBoard(board.id);
      } catch (_) {
        return null;
      }
    }));
    final loaded = details.whereType<DeckBoard>().toList();
    if (loaded.isNotEmpty) return loaded;
    return await fromCache();
  } catch (_) {
    return fromCache();
  }
});

/// 侧栏角标：只读本地缓存算"今天要处理几条"。
///
/// 角标要是也走 [myDayBoardsProvider]，冷启动就得为它把每块看板拉一遍；
/// 缓存本来就是上次同步的结果，拿来当个提示绰绰有余，进页面再拉新的。

/// 侧栏角标：只读本地缓存算"今天要处理几条"。
///
/// 角标要是也走 [myDayBoardsProvider]，冷启动就得为它把每块看板拉一遍；
/// 缓存本来就是上次同步的结果，拿来当个提示绰绰有余，进页面再拉新的。
final myDayBadgeProvider = FutureProvider<int>((ref) async {
  final store = ref.watch(localStoreProvider);
  final account = ref.watch(activeAccountProvider);
  if (store == null || account == null) return 0;
  final cached = await store.readBoards();
  final boards = <DeckBoard>[];
  for (final entry in cached?.boards ?? const <DeckBoard>[]) {
    if (entry.archived) continue;
    final detail = await store.readBoard(entry.id);
    if (detail != null) boards.add(detail.board);
  }
  return collectMyDay(
    boards,
    uid: account.username,
    now: DateTime.now(),
  ).todayCount;
});

/// 「我的一天」页面是否已经打开过。没打开过就不挂它，省掉启动时的跨看板拉取。

/// 「我的一天」的分组结果。日期从 [now] 算，避免跨零点后分组不刷新。
final myDayProvider = FutureProvider<MyDay>((ref) async {
  final boards = await ref.watch(myDayBoardsProvider.future);
  final account = ref.watch(activeAccountProvider);
  return collectMyDay(
    boards,
    uid: account?.username ?? '',
    now: DateTime.now(),
  );
});
