// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../card_detail.dart';

/// 卡片评论：本地优先——断网写的评论先显示成「待同步」，联网后自动发出。
class _CommentsSection extends ConsumerStatefulWidget {
  const _CommentsSection({required this.cardId});

  final int cardId;

  @override
  ConsumerState<_CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends ConsumerState<_CommentsSection> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  int _replyTo = 0;
  String? _replyName;
  bool _sending = false;

  /// 第 1 页由 [commentsProvider] 拉，之后每页存在这里。
  ///
  /// 只累加、不跟 provider 抢：provider 刷新（发/删/改评论）后第 1 页会变，
  /// 合并时按 id 去重，重复的以 provider 那份为准。
  List<DeckComment> _older = const [];
  int _nextOffset = deckCommentPageSize;
  bool _loadingMore = false;
  bool _noMore = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 120) _loadMore();
  }

  /// 往下翻一页更早的评论。服务端按 50 条一页给，返回不满一页就是到底了。
  Future<void> _loadMore() async {
    if (_loadingMore || _noMore) return;
    final client = ref.read(deckClientProvider);
    if (client == null) return;
    setState(() => _loadingMore = true);
    try {
      final page =
          await client.fetchComments(widget.cardId, offset: _nextOffset);
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _nextOffset += page.length;
        _older = [..._older, ...page];
        if (page.length < deckCommentPageSize) _noMore = true;
      });
      // 一页装不下屏幕时接着往下拉，别让用户卡在中间不动。
      if (page.isNotEmpty && _scroll.hasClients) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (_scroll.position.maxScrollExtent <= 0) _loadMore();
        });
      }
    } on DeckException catch (e) {
      if (!mounted) return;
      // 拉失败就停手，把重试机会留给用户手动点按钮。
      setState(() => _loadingMore = false);
      _banner(e.message);
    }
  }

  // 附件/评论拉失败这类错误：走顶部提示，别把底部留给它。
  void _banner(String message) => context.toastError(message);

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    if (text.runes.length > deckCommentMaxLength) {
      _banner(context.s.errorCommentTooLong(deckCommentMaxLength));
      return;
    }
    setState(() => _sending = true);
    final ok = await ref
        .read(deckActionsProvider)
        .addComment(widget.cardId, text, parentId: _replyTo);
    if (!mounted) return;
    setState(() {
      _sending = false;
      if (ok) {
        _controller.clear();
        _replyTo = 0;
        _replyName = null;
      }
    });
  }

  Future<void> _edit(DeckComment comment) async {
    final text = await promptText(
      context,
      title: context.s.commentEditTitle,
      initial: comment.message,
      maxLines: 4,
      confirmLabel: context.s.commentSave,
    );
    if (text == null || !mounted) return;
    final updated = await ref
        .read(deckActionsProvider)
        .editComment(widget.cardId, comment, text);
    if (updated == null || !mounted) return;
    // 改的是更早那几页里的评论时，provider 拿不到它，得就地替换。
    setState(() {
      _older = _older.map((c) => c.id == updated.id ? updated : c).toList();
    });
  }

  Future<void> _delete(DeckComment comment) async {
    final ok = await confirm(
      context,
      title: context.s.deleteCommentTitle,
      detail: comment.pending
          ? context.s.deleteCommentPendingDetail
          : context.s.deleteCommentDetail,
      danger: true,
    );
    if (!ok) return;
    await ref.read(deckActionsProvider).deleteComment(widget.cardId, comment);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(commentsProvider(widget.cardId));
    final comments = mergeCommentPages(
      async.valueOrNull ?? const <DeckComment>[],
      _older,
    );
    final threads = groupComments(comments);
    final uid = ref.watch(activeAccountProvider)?.username ?? '';

    return SingleChildScrollView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, DeckSpace.lg, DeckSpace.xxl, DeckSpace.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.mode_comment_outlined,
                  size: 13, color: DeckPalette.faint),
              const SizedBox(width: 6),
              Text(
                comments.isEmpty
                    ? context.s.tabComments(0)
                    : context.s.commentsHeader(comments.length),
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.faint),
              ),
            ],
          ),
          if (async.hasError)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                async.error.toString(),
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.sub),
              ),
            ),
          const SizedBox(height: 8),
          for (final comment in threads.top) ...[
            _CommentTile(
              comment: comment,
              onReply: () => setState(() {
                _replyTo = comment.id;
                _replyName = comment.actorDisplayName;
              }),
              onDelete: () => _delete(comment),
              // 服务端只让作者改自己的评论，别人的不给入口省得点了 403。
              onEdit:
                  canEditComment(comment, uid) ? () => _edit(comment) : null,
            ),
            for (final reply
                in threads.replies[comment.id] ?? const <DeckComment>[])
              Padding(
                padding: const EdgeInsets.only(left: 20, top: 6),
                child: _CommentTile(
                  comment: reply,
                  onReply: null,
                  onDelete: () => _delete(reply),
                  onEdit:
                      canEditComment(reply, uid) ? () => _edit(reply) : null,
                ),
              ),
          ],
          if (!_noMore && comments.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Center(
                child: DeckLinkButton(
                  label: _loadingMore
                      ? context.s.loading
                      : context.s.commentsLoadMore,
                  color: DeckPalette.faint,
                  busy: _loadingMore,
                  onTap: _loadingMore ? null : _loadMore,
                ),
              ),
            ),
          if (_replyName != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Text(context.s.commentReply(_replyName!),
                      style: TextStyle(
                          fontSize: DeckType.caption,
                          color: DeckPalette.accent)),
                  const SizedBox(width: 6),
                  DeckLinkButton(
                    label: context.s.cancel,
                    color: DeckPalette.faint,
                    onTap: () => setState(() {
                      _replyTo = 0;
                      _replyName = null;
                    }),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          DeckField(
            controller: _controller,
            maxLines: 4,
            hint: context.s.commentHint,
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: DeckButton(
              label:
                  _sending ? context.s.commentSending : context.s.commentSend,
              kind: DeckButtonKind.ghost,
              busy: _sending,
              onTap: _sending ? null : _send,
            ),
          ),
        ],
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.onDelete,
    this.onReply,
    this.onEdit,
  });

  final DeckComment comment;
  final VoidCallback onDelete;
  final VoidCallback? onReply;

  /// 只有自己的评论才有编辑入口（服务端也只允许作者改）。
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final name = comment.actorDisplayName.isEmpty
        ? context.s.me
        : comment.actorDisplayName;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 7, 4, 7),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi.withValues(alpha: 0.7),
        borderRadius: DeckRadius.smAll,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 9,
            backgroundColor: DeckPalette.accent.withValues(alpha: 0.25),
            child: Text(
              name.characters.first.toUpperCase(),
              style:
                  TextStyle(fontSize: DeckType.micro, color: DeckPalette.text),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: DeckType.caption,
                          fontWeight: FontWeight.w600,
                          color: DeckPalette.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      formatRelative(comment.createdAt, strings: context.s),
                      style: TextStyle(
                          fontSize: DeckType.micro, color: DeckPalette.faint),
                    ),
                    if (comment.pending) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: DeckPalette.warn.withValues(alpha: 0.16),
                          borderRadius: DeckRadius.xsAll,
                        ),
                        child: Text(
                          context.s.pendingBadge,
                          style: TextStyle(
                              fontSize: DeckType.micro,
                              color: DeckPalette.warn),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  comment.message,
                  style: TextStyle(
                      fontSize: DeckType.body,
                      color: DeckPalette.text,
                      height: 1.45),
                ),
              ],
            ),
          ),
          if (onEdit != null)
            IconBtn(
              icon: Icons.edit_outlined,
              tooltip: context.s.commentEdit,
              size: 14,
              onTap: onEdit,
            ),
          if (onReply != null)
            IconBtn(
              icon: Icons.reply,
              tooltip: context.s.reply,
              size: 14,
              onTap: onReply,
            ),
          IconBtn(
            icon: Icons.close,
            tooltip: context.s.deleteComment,
            size: 14,
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}
