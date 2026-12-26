// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_nc_deck/src/core/calendar_link.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/core/system_calendar.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';

/// 卡片到期日 ↔ 系统日历日程的双向同步。
///
/// 规则：
/// - 一对一绑定：一张卡最多一条日程，绑定时把两边「上次同步的样子」记进
///   [CalendarLink]，靠它判断这一轮是谁改了。
/// - Deck 改（到期日/标题/完成/删除）→ 改或删那条日程。
/// - 日历改（拖到别的日子）→ 改回卡片的到期日。日历里删掉日程，只有在 Deck
///   侧自上次同步后没动过时才清空到期日；Deck 侧刚改过就重建日程，不当成删除。
/// - 两边都改 → 谁后改谁生效：日程的 `lastModified` 和卡片的 `lastModified`
///   比，日历更新就用日历的日期，否则把日历改回 Deck 的日期。
/// - 自己写完立刻把基线刷成新时间，避免读回时把自己的写入当成外部改动。
/// - 关掉开关只停同步，不删已经写进去的日程：日历里有用户的其它日程，不擅自删。
class CalendarSync {
  CalendarSync(this._ref);

  final Ref _ref;
  final SystemCalendar _calendar = const SystemCalendar();

  /// 一次只跑一个写入/对账，避免连点保存时两次 upsert 抢同一个事件 id。
  Future<void> _tail = Future<void>.value();

  LocalStore? get _store => _ref.read(localStoreProvider);

  Future<DeckSettings> get _settings => _ref.read(settingsProvider.future);

  Future<void> _saveSettings(DeckSettings settings) async {
    await _ref.read(configStoreProvider).save(settings);
    _ref.invalidate(settingsProvider);
    await _ref.read(settingsProvider.future);
  }

  Future<bool> get _enabled async =>
      (await _settings).calendarSync && SystemCalendar.supported;

  /// 打开开关时用：要权限、拿日历 id，成功后把已缓存的看板回填一遍。
  /// 返回 false 表示用户没给权限或平台不支持，界面应把开关退回去。
  Future<bool> enable() async {
    if (!SystemCalendar.supported) return false;
    if (!await _calendar.ensureAccess()) return false;
    final calendar = await _calendar.ensureCalendar();
    if (calendar == null) return false;
    final settings = await _settings;
    await _saveSettings(
      settings.copyWith(calendarSync: true, calendarId: calendar.id),
    );
    await syncAll();
    return true;
  }

  /// 关闭开关：只停同步，不动已经写进去的日程。
  Future<void> disable() async {
    final settings = await _settings;
    await _saveSettings(settings.copyWith(calendarSync: false));
  }

  Future<void> setCalendar(String calendarId) async {
    final settings = await _settings;
    await _saveSettings(
      settings.copyWith(calendarSync: true, calendarId: calendarId),
    );
    await syncAll();
  }

  /// 全量对账：先把缓存里的到期卡片写进日历，再把日历里的改动读回来。
  Future<void> syncAll() {
    return _enqueue(() async {
      if (!await _enabled) return;
      final store = _store;
      if (store == null) return;
      final cached = await store.readBoards();
      if (cached == null) return;

      final links = await store.readCalendarLinks();
      final live = <int, CalendarLink>{};

      for (final entry in cached.boards) {
        final board = await store.readBoard(entry.id);
        if (board == null) continue;
        for (final stack in board.board.stacks) {
          for (final card in stack.cards) {
            await _pushCard(board.board, stack, card, links, live);
          }
        }
      }
      await store.writeCalendarLinks(live);

      // 写入后的基线已经是最新的，接着读回用户在此之前做过的日历改动。
      await _pullLocked();
    });
  }

  /// 只读回日历改动（启动、切回前台、手动「立即同步」用）。
  Future<void> pullChanges() => _enqueue(_pullLocked);

  /// 单张卡片保存后调用（改标题、改到期、标记完成都会走这里）。
  Future<void> onCardSaved(DeckBoard board, DeckCard card) {
    return _enqueue(() async {
      if (!await _enabled) return;
      final store = _store;
      if (store == null) return;
      final links = await store.readCalendarLinks();
      final live = <int, CalendarLink>{};
      final stack =
          board.stacks.where((s) => s.id == card.stackId).firstOrNull;
      await _pushCard(board, stack, card, links, live);
      final merged = Map<int, CalendarLink>.of(links);
      merged.removeWhere((id, _) => id == card.id && !live.containsKey(id));
      merged.addAll(live);
      await store.writeCalendarLinks(merged);
    });
  }

  /// 卡片被删掉时调用。
  Future<void> onCardDeleted(int cardId) {
    return _enqueue(() async {
      final store = _store;
      if (store == null) return;
      final links = await store.readCalendarLinks();
      final link = links.remove(cardId);
      if (link == null) return;
      await _calendar.deleteEvent(link.eventId);
      await store.writeCalendarLinks(links);
    });
  }

  // --- 写：Deck → 日历 ---

  Future<void> _pushCard(
    DeckBoard board,
    DeckStack? stack,
    DeckCard card,
    Map<int, CalendarLink> links,
    Map<int, CalendarLink> live,
  ) async {
    final store = _store;
    final existing = links[card.id];
    final due = card.dueDate;

    // 没有到期日、已完成、或者还只是排队中的本地卡（负 id）：不该有日程。
    if (due == null || card.done != null || card.id < 0) {
      if (existing != null) {
        await _calendar.deleteEvent(existing.eventId);
        if (store != null) links.remove(card.id);
      }
      return;
    }

    final settings = await _settings;
    final title = card.title.isEmpty ? 'Deck' : card.title;
    final eventId = await _calendar.upsertEvent(
      SystemCalendarEvent(
        eventId: existing?.eventId,
        calendarId: settings.calendarId,
        title: title,
        start: due,
        allDay: _looksAllDay(due),
        notes: [
          if (stack != null) '${board.title} · ${stack.title}',
          if (card.description.trim().isNotEmpty) card.description.trim(),
        ].join('\n'),
      ),
    );
    if (eventId == null) return;
    live[card.id] = CalendarLink(
      eventId: eventId,
      dueMs: due.millisecondsSinceEpoch,
      title: title,
      cardModified: card.lastModified,
      eventModifiedMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  // --- 读：日历 → Deck ---

  /// 调用方必须已经在 [_enqueue] 里，不要直接调。
  Future<void> _pullLocked() async {
    if (!await _enabled) return;
    final store = _store;
    if (store == null) return;
    final links = await store.readCalendarLinks();
    if (links.isEmpty) return;

    final states = await _calendar.readEvents(
      links.values.map((l) => l.eventId).toList(),
    );
    // 读不回来（没权限/异常）就这一轮不对账，别把读失败当成日程被删。
    if (states == null) {
      DeckLog.instance.warn('calendar', 'pull: readEvents failed, skip round');
      return;
    }

    final cached = await store.readBoards();
    if (cached == null) return;
    final index = <int, _CardRef>{};
    for (final entry in cached.boards) {
      final cachedBoard = await store.readBoard(entry.id);
      if (cachedBoard == null) continue;
      for (final stack in cachedBoard.board.stacks) {
        for (final card in stack.cards) {
          index[card.id] = _CardRef(cachedBoard.board, stack, card);
        }
      }
    }

    final actions = _ref.read(deckActionsProvider);
    final touched = <int, CalendarLink>{};
    final dropped = <int>{};

    for (final entry in links.entries) {
      final cardId = entry.key;
      final link = entry.value;
      final ref = index[cardId];
      if (ref == null) {
        // 这张卡不在本地缓存里（看板还没拉下来）。不能当成删除断绑定：
        // 断掉之后重新写会多出一条重复日程，所以这一轮跳过。
        continue;
      }
      final card = ref.card;
      final state = states[link.eventId];

      // 卡片已完成 / 没到期：日程该没了，_pushCard 会处理，这里不碰。
      if (card.dueDate == null || card.done != null) continue;

      if (state == null) {
        // 日历里没了这条日程。
        if (card.lastModified <= link.cardModified) {
          // Deck 自上次同步后没动过 → 是用户在日历里删的，清空到期日。
          await actions.setCardDueFromCalendar(
            ref.board,
            card,
            due: null,
            clear: true,
          );
          dropped.add(cardId);
        } else {
          // Deck 刚改过 → 重建日程，别把 Deck 的改动吞掉。
          final merged = <int, CalendarLink>{};
          await _pushCard(ref.board, ref.stack, card, links, merged);
          if (merged[cardId] case final rebuilt?) touched[cardId] = rebuilt;
        }
        continue;
      }

      final eventChanged = state.modifiedMs > link.eventModifiedMs + 1500;
      final deckChanged = card.dueDate!.millisecondsSinceEpoch != link.dueMs;
      if (!eventChanged) {
        // 日历没动：Deck 动了就写过去（Deck 没动就什么都不用做）。
        if (deckChanged) {
          final merged = <int, CalendarLink>{};
          await _pushCard(ref.board, ref.stack, card, links, merged);
          if (merged[cardId] case final pushed?) touched[cardId] = pushed;
        }
        continue;
      }

      // 日历动过。谁后改谁生效：日历的修改时间和卡片的 lastModified 比。
      final eventSeconds = state.modifiedMs ~/ 1000;
      final calendarWins = !deckChanged || eventSeconds >= card.lastModified;
      if (calendarWins) {
        final next = state.start;
        final same = card.dueDate!.millisecondsSinceEpoch ==
            next.millisecondsSinceEpoch;
        if (!same) {
          await actions.setCardDueFromCalendar(ref.board, card, due: next);
        }
        touched[cardId] = link.copyWith(
          dueMs: next.millisecondsSinceEpoch,
          cardModified: card.lastModified,
          eventModifiedMs: state.modifiedMs,
          title: card.title,
        );
      } else {
        final merged = <int, CalendarLink>{};
        await _pushCard(ref.board, ref.stack, card, links, merged);
        if (merged[cardId] case final pushed?) touched[cardId] = pushed;
      }
    }

    if (touched.isEmpty && dropped.isEmpty) {
      DeckLog.instance.info(
          'calendar', 'pull: ${links.length} link(s) · no change');
      return;
    }
    DeckLog.instance.info(
      'calendar',
      'pull: ${links.length} link(s) · updated ${touched.length} · '
      'dropped ${dropped.length}',
    );
    final merged = Map<int, CalendarLink>.of(links);
    dropped.forEach(merged.remove);
    merged.addAll(touched);
    await store.writeCalendarLinks(merged);
  }

  /// Deck 的到期日只有「日期」语义，服务器给的是当天 00:00 UTC。带具体时分的
  /// 才当定时日程，整点零分零秒一律按全天处理。
  static bool _looksAllDay(DateTime due) {
    final local = due.toLocal();
    return local.hour == 0 && local.minute == 0 && local.second == 0;
  }

  Future<void> _enqueue(Future<void> Function() job) {
    final next = _tail.then((_) async {
      try {
        await job();
      } catch (_) {
        // 日历是附加能力：同步失败不能让卡片保存流程报错。
      }
    });
    _tail = next;
    return next;
  }
}

/// 对账时要用到「卡片属于哪个看板、哪一列」，缓存里现查一遍。
class _CardRef {
  const _CardRef(this.board, this.stack, this.card);

  final DeckBoard board;
  final DeckStack stack;
  final DeckCard card;
}
