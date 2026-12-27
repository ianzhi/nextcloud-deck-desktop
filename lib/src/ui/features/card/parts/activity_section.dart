// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../card_detail.dart';

/// 卡片的活动流（只读）。数据来自 Nextcloud 活动应用，需要联网。
///
/// 分页说明：活动接口只有 `since`（比某条更新）和 `limit`，没有 offset，拿不到
/// "更老的一页"。所以「加载更早」= 把 limit 放大一页重拉一次，按 activity id
/// 去重后并进来；什么时候返回的条数少于请求的 limit，就说明到底了。
class _ActivitySection extends ConsumerStatefulWidget {
  const _ActivitySection({required this.cardId});

  final int cardId;

  @override
  ConsumerState<_ActivitySection> createState() => _ActivitySectionState();
}

class _ActivitySectionState extends ConsumerState<_ActivitySection> {
  /// 已经请求过的 limit（首屏是 provider 那 60 条）。
  int _limit = deckActivityPageSize;
  bool _loadingMore = false;
  bool _noMore = false;
  String? _error;

  Future<void> _loadMore() async {
    if (_loadingMore || _noMore) return;
    setState(() {
      _loadingMore = true;
      _error = null;
    });
    final next = _limit + deckActivityPageSize;
    try {
      // 直接按更大的 limit 取一份：取到过就会留在 family 缓存里，build 那边
      // watch 的是同一个 key，不会重复请求。
      final items = await ref.read(activityProvider(next).future);
      if (!mounted) return;
      setState(() {
        _limit = next;
        _noMore = items.length < next;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(activityProvider(_limit));
    final all = async.valueOrNull ?? const <DeckActivity>[];
    final mine = all.where((a) => a.card?.id == widget.cardId).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, DeckSpace.lg, DeckSpace.xxl, DeckSpace.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.history, size: 13, color: DeckPalette.faint),
              const SizedBox(width: 6),
              Text(context.s.tabActivity,
                  style: TextStyle(
                      fontSize: DeckType.caption, color: DeckPalette.faint)),
              const Spacer(),
              IconBtn(
                icon: Icons.refresh,
                tooltip: context.s.refreshActivity,
                size: 13,
                onTap: () {
                  setState(() {
                    _limit = deckActivityPageSize;
                    _noMore = false;
                    _error = null;
                  });
                  ref.invalidate(activityProvider(_limit));
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (async.isLoading && all.isEmpty)
            Text(context.s.loading,
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.faint))
          else if (async.hasError)
            Text(
              context.s.activityNeedsNetwork,
              style: TextStyle(
                  fontSize: DeckType.caption, color: DeckPalette.faint),
            )
          else if (mine.isEmpty)
            Text(context.s.activityEmpty,
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.faint))
          else
            for (final item in mine)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child:
                          Icon(Icons.circle, size: 5, color: DeckPalette.faint),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        item.subject,
                        style: TextStyle(
                            fontSize: DeckType.caption,
                            color: DeckPalette.sub,
                            height: 1.45),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      formatRelative(item.datetime, strings: context.s),
                      style: TextStyle(
                          fontSize: DeckType.micro, color: DeckPalette.faint),
                    ),
                  ],
                ),
              ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: DeckSpace.xs),
              child: Text(
                context.s.notificationActionFailed(_error!),
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.danger),
              ),
            ),
          if (mine.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: DeckSpace.xs),
              child: Center(
                child: _noMore
                    ? Text(
                        context.s.activityAllLoaded,
                        style: TextStyle(
                            fontSize: DeckType.caption,
                            color: DeckPalette.faint),
                      )
                    : DeckLinkButton(
                        label: _loadingMore
                            ? context.s.loading
                            : context.s.activityLoadMore,
                        color: DeckPalette.faint,
                        busy: _loadingMore,
                        onTap: _loadingMore ? null : _loadMore,
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
