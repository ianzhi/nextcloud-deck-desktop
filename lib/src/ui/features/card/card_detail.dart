// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:file_picker/file_picker.dart';
import 'package:flutter_nc_deck/src/core/comment_threads.dart';
import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/card/attachment_preview.dart';
import 'package:flutter_nc_deck/src/ui/features/card/attachment_source.dart';
import 'package:flutter_nc_deck/src/ui/features/card/files_picker.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 打开卡片详情（编辑标题 / 描述 / 到期日 / 标签 / 所属列，归档与删除）。
Future<void> showCardDetail(
  BuildContext context, {
  required DeckBoard board,
  required DeckCard card,
}) {
  // 手机上不弹出框：整页打开，带系统返回手势，键盘弹出也不会把内容压成一条。
  if (isCompactWidth(context)) {
    return Navigator.of(context).push<void>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => CardDetailPage(board: board, card: card),
    ));
  }
  return showDialog<void>(
    context: context,
    builder: (context) => CardDetailDialog(board: board, card: card),
  );
}

/// 窄屏下卡片详情的整页外壳。
class CardDetailPage extends StatelessWidget {
  const CardDetailPage({super.key, required this.board, required this.card});

  final DeckBoard board;
  final DeckCard card;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: SafeArea(
        top: false,
        bottom: false,
        child: CardDetailDialog(board: board, card: card, fullScreen: true),
      ),
    );
  }
}

class CardDetailDialog extends ConsumerStatefulWidget {
  const CardDetailDialog({
    super.key,
    required this.board,
    required this.card,
    this.fullScreen = false,
  });

  final DeckBoard board;
  final DeckCard card;

  /// 由 [CardDetailPage] 打开时铺满整屏，不再套一层 Dialog。
  final bool fullScreen;

  @override
  ConsumerState<CardDetailDialog> createState() => _CardDetailDialogState();
}

class _CardDetailDialogState extends ConsumerState<CardDetailDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  late final TextEditingController _title;
  late final TextEditingController _description;
  late DateTime? _due;
  late Set<int> _labelIds;
  late int _stackId;
  late String? _color;

  /// 完成状态在 Deck 里是时间戳，编辑时先只记「完成 / 未完成」，保存时再定时间。
  late bool _isDone;
  bool _busy = false;

  DeckCard get card => widget.card;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: card.title);
    _description = TextEditingController(text: card.description);
    _due = card.dueDate;
    _labelIds = card.labels.map((l) => l.id).toSet();
    _stackId = card.stackId;
    _color = card.color;
    _isDone = card.isDone;
  }

  @override
  void dispose() {
    _tabs.dispose();
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  List<DeckLabel> get _selectedLabels =>
      widget.board.labels.where((l) => _labelIds.contains(l.id)).toList();

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final actions = ref.read(deckActionsProvider);
    final old = card;
    final sameStack = _stackId == card.stackId;

    final ok = await actions.updateCard(
      widget.board,
      card,
      title:
          _title.text.trim().isEmpty ? context.s.untitled : _title.text.trim(),
      description: _description.text,
      dueDate: _due,
      clearDueDate: _due == null,
      done: _isDone ? (card.done ?? DateTime.now()) : null,
      clearDone: !_isDone,
      labels: _selectedLabels,
      color: _color,
      clearColor: _color == null,
    );
    if (!mounted) return;

    if (ok && !sameStack) {
      final target = widget.board.stackById(_stackId);
      if (target != null) await actions.moveCard(widget.board, old, target);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop();
  }

  Future<void> _archive() async {
    setState(() => _busy = true);
    await ref.read(deckActionsProvider).archiveCard(widget.board, card);
    if (!mounted) return;
    setState(() => _busy = false);
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      title: context.s.deleteCardTitle(card.title),
      detail: context.s.deleteCardDetail,
      danger: true,
    );
    if (!ok) return;
    setState(() => _busy = true);
    await ref.read(deckActionsProvider).deleteCard(widget.board, card);
    if (!mounted) return;
    setState(() => _busy = false);
    Navigator.of(context).pop();
  }

  Future<void> _openWeb() async {
    final client = ref.read(deckClientProvider);
    if (client == null) return;
    final uri = Uri.parse(client.cardWebUrl(widget.board.id, card.id));
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final stacks = widget.board.activeStacks;
    // 页签上的数字用实际拉到的条数，卡片自带的 count 可能已经过期
    // （服务器上删掉附件后 attachmentCount 不会跟着降）。
    final attachmentCount =
        ref.watch(attachmentsProvider(card.id)).valueOrNull?.length ??
            card.attachmentCount;
    final commentCount =
        ref.watch(commentsProvider(card.id)).valueOrNull?.length ??
            card.commentCount;
    final sheet = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.fullScreen)
          // 整页打开：标题栏用卡片标题，返回箭头和系统返回手势同一个语义。
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _title,
            builder: (context, value, _) => MobileTitleBar(
              title: value.text.trim().isEmpty
                  ? context.s.cardSheetTitle
                  : value.text,
              leading: TitleBarAction(
                icon: Icons.arrow_back,
                tooltip: context.s.close,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(
                DeckSpace.xxl, DeckSpace.lg, DeckSpace.lg, DeckSpace.sm),
            child: Row(
              children: [
                Text(
                  context.s.cardSheetTitle,
                  style: TextStyle(
                    fontSize: DeckType.body,
                    fontWeight: FontWeight.w600,
                    color: DeckPalette.faint,
                  ),
                ),
                const Spacer(),
                IconBtn(
                  icon: Icons.open_in_new,
                  tooltip: context.s.openInWeb,
                  onTap: _openWeb,
                ),
                IconBtn(
                  icon: Icons.close,
                  tooltip: context.s.close,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          dividerColor: DeckPalette.border,
          labelColor: DeckPalette.text,
          unselectedLabelColor: DeckPalette.faint,
          indicatorColor: DeckPalette.accent,
          indicatorSize: TabBarIndicatorSize.label,
          labelStyle: const TextStyle(
              fontSize: DeckType.body, fontWeight: FontWeight.w600),
          unselectedLabelStyle: const TextStyle(fontSize: DeckType.body),
          tabs: [
            Tab(height: 36, text: context.s.tabDetails),
            Tab(
              height: 36,
              text: context.s.tabAttachments(attachmentCount),
            ),
            Tab(
              height: 36,
              text: context.s.tabComments(commentCount),
            ),
            Tab(height: 36, text: context.s.tabActivity),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                    DeckSpace.xxl, DeckSpace.lg, DeckSpace.xxl, DeckSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _title,
                      style: TextStyle(
                        fontSize: DeckType.title,
                        fontWeight: FontWeight.w600,
                        color: DeckPalette.text,
                      ),
                      decoration: InputDecoration(
                        hintText: context.s.cardTitleHint,
                        hintStyle: TextStyle(color: DeckPalette.faint),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: DeckSpace.md),
                      child: const DeckHairline(),
                    ),
                    DeckField(
                      controller: _description,
                      minLines: 5,
                      maxLines: 12,
                      hint: context.s.descriptionHint,
                    ),
                    const SizedBox(height: 14),
                    _Row(
                      label: context.s.stackField,
                      child: DropdownButton<int>(
                        value: _stackId,
                        isDense: true,
                        underline: const SizedBox.shrink(),
                        dropdownColor: DeckPalette.surfaceHi,
                        style: TextStyle(
                            fontSize: DeckType.body, color: DeckPalette.text),
                        items: [
                          for (final stack in stacks)
                            DropdownMenuItem(
                                value: stack.id, child: Text(stack.title)),
                        ],
                        onChanged: (value) =>
                            setState(() => _stackId = value ?? _stackId),
                      ),
                    ),
                    _Row(
                      label: context.s.dueField,
                      child: Row(
                        children: [
                          Text(
                            _due == null
                                ? context.s.notSet
                                : '${_due!.year}/${_due!.month}/${_due!.day}',
                            style: TextStyle(
                              fontSize: DeckType.body,
                              color: _due == null
                                  ? DeckPalette.faint
                                  : DeckPalette.text,
                            ),
                          ),
                          const SizedBox(width: 8),
                          DeckLinkButton(
                            label: context.s.pickDate,
                            dense: false,
                            onTap: _pickDue,
                          ),
                          if (_due != null)
                            DeckLinkButton(
                              label: context.s.clearDate,
                              dense: false,
                              color: DeckPalette.sub,
                              onTap: () => setState(() => _due = null),
                            ),
                        ],
                      ),
                    ),
                    _Row(
                      label: context.s.statusField,
                      child: Expanded(
                        child: Row(
                          children: [
                            _isDone
                                ? DoneChip(at: card.done ?? DateTime.now())
                                : Text(
                                    context.s.statusOpen,
                                    style: TextStyle(
                                        fontSize: DeckType.body,
                                        color: DeckPalette.faint),
                                  ),
                            const Spacer(),
                            DeckLinkButton(
                              label: _isDone
                                  ? context.s.markUndone
                                  : context.s.markDone,
                              dense: false,
                              color: _isDone ? DeckPalette.sub : DeckPalette.ok,
                              onTap: () => setState(() => _isDone = !_isDone),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      context.s.colorField,
                      style: TextStyle(
                          fontSize: DeckType.caption, color: DeckPalette.faint),
                    ),
                    const SizedBox(height: 6),
                    _ColorPicker(
                      selected: _color,
                      onPick: (value) => setState(() => _color = value),
                    ),
                    const SizedBox(height: 10),
                    _AssigneesSection(board: widget.board, card: card),
                    const SizedBox(height: 10),
                    Text(
                      context.s.labelsField,
                      style: TextStyle(
                          fontSize: DeckType.caption, color: DeckPalette.faint),
                    ),
                    const SizedBox(height: 6),
                    if (widget.board.labels.isEmpty)
                      Text(
                        context.s.noLabelsInBoard,
                        style: TextStyle(
                            fontSize: DeckType.caption,
                            color: DeckPalette.faint),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final label in widget.board.labels)
                            _LabelChip(
                              label: label,
                              selected: _labelIds.contains(label.id),
                              onTap: () => setState(() {
                                if (!_labelIds.remove(label.id)) {
                                  _labelIds.add(label.id);
                                }
                              }),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              _AttachmentsSection(board: widget.board, card: card),
              _CommentsSection(cardId: card.id),
              _ActivitySection(cardId: card.id),
            ],
          ),
        ),
        const DeckHairline(),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Row(
            children: [
              IconBtn(
                icon: Icons.archive_outlined,
                tooltip: context.s.archiveCardAction,
                onTap: _busy ? null : _archive,
              ),
              IconBtn(
                icon: Icons.delete_outline,
                tooltip: context.s.delete,
                color: DeckPalette.danger,
                onTap: _busy ? null : _delete,
              ),
              const Spacer(),
              DeckLinkButton(
                label: context.s.cancel,
                onTap: () => Navigator.of(context).pop(),
                color: DeckPalette.sub,
              ),
              const SizedBox(width: 8),
              PrimaryButton(
                  label: context.s.save, onTap: _save, busy: _busy),
            ],
          ),
        ),
      ],
    );

    if (widget.fullScreen) {
      // 页面已经由 [CardDetailPage] 提供了 Scaffold 和安全区。
      return sheet;
    }
    return Dialog(
      backgroundColor: DeckPalette.surface,
      insetPadding: const EdgeInsets.all(40),
      shape: RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
        child: sheet,
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: TextStyle(
                  fontSize: DeckType.caption, color: DeckPalette.faint),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _LabelChip extends StatelessWidget {
  const _LabelChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final DeckLabel label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: DeckCursor.click,
      borderRadius: DeckRadius.smAll,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: label.uiColor.withValues(alpha: selected ? 0.32 : 0.1),
          borderRadius: DeckRadius.smAll,
          border: Border.all(
            color: label.uiColor.withValues(alpha: selected ? 0.9 : 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check, size: 10, color: DeckPalette.text),
              const SizedBox(width: 3),
            ],
            Text(
              label.title,
              style: TextStyle(
                fontSize: DeckType.caption,
                color: selected ? DeckPalette.text : label.uiColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Deck 网页端用的那一套卡片颜色。
const _cardColors = <String>[
  'FF0000',
  'FF7A00',
  'FFC500',
  '00C93A',
  '00BCD4',
  '4C8DFF',
  'B44CFF',
  'FF4C9E',
  '8E8E93',
];

class _ColorPicker extends StatelessWidget {
  const _ColorPicker({required this.selected, required this.onPick});

  final String? selected;
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.xlAll,
          onTap: () => onPick(null),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: DeckRadius.xlAll,
              border: Border.all(
                color:
                    selected == null ? DeckPalette.accent : DeckPalette.border,
              ),
            ),
            child: Text(
              context.s.none,
              style: TextStyle(
                fontSize: DeckType.caption,
                color: selected == null ? DeckPalette.text : DeckPalette.sub,
              ),
            ),
          ),
        ),
        for (final hex in _cardColors)
          Tooltip(
            message: '#$hex',
            child: InkWell(
              mouseCursor: DeckCursor.click,
              borderRadius: DeckRadius.xlAll,
              onTap: () => onPick(hex),
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: _hexColor(hex),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color:
                        selected == hex ? DeckPalette.text : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Color _hexColor(String hex) {
  final value = int.tryParse(hex, radix: 16) ?? 0x8E8E93;
  return Color(0xFF000000 | value);
}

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

  void _banner(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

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

/// 负责人：卡片的 assignedUsers 存 uid，显示名来自看板成员列表。
class _AssigneesSection extends ConsumerWidget {
  const _AssigneesSection({required this.board, required this.card});

  final DeckBoard board;
  final DeckCard card;

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    List<DeckBoardParticipant> participants,
  ) async {
    final chosen = await showDialog<DeckBoardParticipant>(
      context: context,
      builder: (context) => _ParticipantPicker(participants: participants),
    );
    if (chosen == null || !context.mounted) return;
    await ref
        .read(deckActionsProvider)
        .setAssignee(board, card, chosen.uid, assigned: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(boardParticipantsProvider(board.id));
    final participants = async.valueOrNull ?? const <DeckBoardParticipant>[];
    final byUid = {for (final p in participants) p.uid: p};
    final unassigned =
        participants.where((p) => !card.assignedUsers.contains(p.uid)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.s.assigneesField,
              style: TextStyle(
                  fontSize: DeckType.caption, color: DeckPalette.faint),
            ),
            const Spacer(),
            if (unassigned.isNotEmpty)
              DeckLinkButton(
                label: '+ ${context.s.addAssignee}',
                onTap: () => _pick(context, ref, unassigned),
              ),
          ],
        ),
        const SizedBox(height: 2),
        if (async.hasError)
          Text(
            context.s.assigneesLoadFailed('${async.error}'),
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
          )
        else if (participants.isEmpty)
          Text(
            context.s.noParticipants,
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
          )
        else if (card.assignedUsers.isEmpty)
          Text(
            context.s.noAssignees,
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final uid in card.assignedUsers)
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 3, 4, 3),
                  decoration: BoxDecoration(
                    color: DeckPalette.surfaceHi,
                    borderRadius: DeckRadius.smAll,
                    border: Border.all(color: DeckPalette.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        byUid[uid]?.displayName ?? uid,
                        style: TextStyle(
                          fontSize: DeckType.caption,
                          color: DeckPalette.text,
                        ),
                      ),
                      const SizedBox(width: 2),
                      InkWell(
                        mouseCursor: DeckCursor.click,
                        onTap: () => ref
                            .read(deckActionsProvider)
                            .setAssignee(board, card, uid, assigned: false),
                        child: Tooltip(
                          message: context.s.removeAssignee(
                            byUid[uid]?.displayName ?? uid,
                          ),
                          child: Icon(Icons.close,
                              size: 12, color: DeckPalette.faint),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _ParticipantPicker extends StatelessWidget {
  const _ParticipantPicker({required this.participants});

  final List<DeckBoardParticipant> participants;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: DeckPalette.surface,
      shape: RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380, maxHeight: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.s.assigneesField,
                style: TextStyle(
                  fontSize: DeckType.title,
                  fontWeight: FontWeight.w600,
                  color: DeckPalette.text,
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final p in participants)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.person_outline,
                            size: 18, color: DeckPalette.sub),
                        title: Text(
                          p.displayName,
                          style: TextStyle(
                              fontSize: DeckType.body, color: DeckPalette.text),
                        ),
                        subtitle: p.displayName == p.uid
                            ? null
                            : Text(
                                p.uid,
                                style: TextStyle(
                                    fontSize: DeckType.micro,
                                    color: DeckPalette.faint),
                              ),
                        onTap: () => Navigator.of(context).pop(p),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 附件页：列表 + 上传 + 打开 + 删除。
class _AttachmentsSection extends ConsumerWidget {
  const _AttachmentsSection({required this.board, required this.card});

  final DeckBoard board;
  final DeckCard card;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final client = ref.read(deckClientProvider);
    if (client == null) return;
    await launchUrl(
      Uri.parse(client.cardWebUrl(board.id, card.id)),
      mode: LaunchMode.externalApplication,
    );
  }

  /// 统一的上传入口：先问「本机还是网盘」，再走对应分支。
  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final source = await showAttachmentSourcePicker(context);
    if (source == null || !context.mounted) return;
    switch (source) {
      case AttachmentSource.device:
        await _upload(context, ref);
      case AttachmentSource.cloud:
        await _shareFromFiles(context, ref);
    }
  }

  /// 从本机挑文件直接传给 Deck（multipart 到 OCS 的附件接口）。
  Future<void> _upload(BuildContext context, WidgetRef ref) async {
    final result = await FilePicker.platform.pickFiles(withData: true);
    if (result == null || result.files.isEmpty) return;
    final file = result.files.single;
    final bytes = file.bytes;
    // 桌面端 withData 会把内容读进内存；读不到就当用户取消，不折腾临时文件。
    if (bytes == null) return;
    await ref.read(deckActionsProvider).uploadAttachment(
          board,
          card,
          fileName: file.name,
          bytes: bytes,
        );
  }

  /// 从网盘（Nextcloud Files）挑一个已有文件，挂成卡片附件（不复制）。
  Future<void> _shareFromFiles(BuildContext context, WidgetRef ref) async {
    final entry = await showNextcloudFilePicker(context, ref);
    if (entry == null) return;
    await ref.read(deckActionsProvider).attachFileFromFiles(
          board,
          card,
          fileName: entry.name,
          path: entry.path,
        );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    DeckAttachment attachment,
  ) async {
    final ok = await confirm(
      context,
      title: context.s.removeAttachmentTitle(attachment.fileName),
      detail: context.s.removeAttachmentDetail,
      danger: true,
    );
    if (!ok) return;
    await ref
        .read(deckActionsProvider)
        .deleteAttachment(board, card, attachment);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(attachmentsProvider(card.id));
    final all = async.valueOrNull ?? const <DeckAttachment>[];
    final showDeleted = ref.watch(attachmentShowDeletedProvider(card.id));
    // 软删的附件默认藏起来，需要恢复时才展开看。
    final items = all.where((a) => showDeleted || !a.isDeleted).toList();
    final deletedCount = all.where((a) => a.isDeleted).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, DeckSpace.lg, DeckSpace.xxl, DeckSpace.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                context.s.tabAttachments(items.length),
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.faint),
              ),
              const Spacer(),
              IconBtn(
                icon: Icons.add,
                tooltip: context.s.addAttachmentTitle,
                size: 16,
                onTap: () => _add(context, ref),
              ),
              const SizedBox(width: 2),
              if (deletedCount > 0)
                IconBtn(
                  icon: showDeleted
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  tooltip: showDeleted
                      ? context.s.attachmentHideDeleted
                      : context.s.attachmentShowDeleted,
                  size: 13,
                  onTap: () => ref
                      .read(attachmentShowDeletedProvider(card.id).notifier)
                      .state = !showDeleted,
                ),
              IconBtn(
                icon: Icons.refresh,
                tooltip: context.s.refresh,
                size: 13,
                onTap: () => ref.invalidate(attachmentsProvider(card.id)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (async.isLoading && items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(context.s.loading,
                  style: TextStyle(
                      fontSize: DeckType.caption, color: DeckPalette.faint)),
            )
          else if (async.hasError)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DeckPalette.surfaceHi,
                borderRadius: DeckRadius.smAll,
              ),
              child: Text(
                context.s.attachmentsError(async.error ?? ''),
                style: TextStyle(
                    fontSize: DeckType.caption, color: DeckPalette.sub),
              ),
            )
          else if (items.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: DeckPalette.surfaceHi,
                borderRadius: DeckRadius.smAll,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.s.attachmentsEmpty,
                    style: TextStyle(
                        fontSize: DeckType.body, color: DeckPalette.sub),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: DeckButton(
                      label: context.s.addAttachmentTitle,
                      kind: DeckButtonKind.ghost,
                      dense: true,
                      onTap: () => _add(context, ref),
                    ),
                  ),
                ],
              ),
            )
          else
            for (final attachment in items)
              // 整行可点：图片、文本就地预览，其它类型落盘后提示路径。
              // 附件要带认证去取字节，系统浏览器拿不到，只能应用自己拉。
              InkWell(
                mouseCursor: DeckCursor.click,
                borderRadius: DeckRadius.smAll,
                // 已删除的附件取不到内容，别让人点了报错。
                onTap: attachment.isDeleted
                    ? null
                    : () => showAttachmentPreview(
                          context,
                          ref,
                          board: board,
                          card: card,
                          attachment: attachment,
                        ),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.fromLTRB(9, 7, 4, 7),
                  decoration: BoxDecoration(
                    color: DeckPalette.surfaceHi.withValues(alpha: 0.7),
                    borderRadius: DeckRadius.smAll,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        attachment.isImage
                            ? Icons.image_outlined
                            : Icons.insert_drive_file_outlined,
                        size: 15,
                        color: DeckPalette.sub,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    attachment.fileName.isEmpty
                                        ? context.s
                                            .attachmentLabel(attachment.id)
                                        : attachment.fileName,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: DeckType.body,
                                        color: attachment.isDeleted
                                            ? DeckPalette.faint
                                            : DeckPalette.text),
                                  ),
                                ),
                                if (attachment.isDeleted) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 4, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: DeckPalette.warn
                                          .withValues(alpha: 0.16),
                                      borderRadius: DeckRadius.xsAll,
                                    ),
                                    child: Text(
                                      context.s.attachmentDeletedTag,
                                      style: TextStyle(
                                          fontSize: DeckType.micro,
                                          color: DeckPalette.warn),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (attachment.path != null ||
                                attachment.size != null)
                              Text(
                                [
                                  if (attachment.path != null) attachment.path!,
                                  if (attachment.size != null)
                                    _formatSize(attachment.size!),
                                ].join(' · '),
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: DeckType.micro,
                                    color: DeckPalette.faint),
                              ),
                          ],
                        ),
                      ),
                      if (attachment.isDeleted)
                        IconBtn(
                          icon: Icons.restore,
                          tooltip: context.s.restoreAttachment,
                          size: 14,
                          onTap: () => ref
                              .read(deckActionsProvider)
                              .restoreAttachment(board, card, attachment),
                        )
                      else
                        IconBtn(
                          icon: Icons.open_in_new,
                          tooltip: context.s.openInWeb,
                          size: 14,
                          onTap: () => _open(context, ref),
                        ),
                      IconBtn(
                        icon: Icons.close,
                        tooltip: context.s.removeAttachment,
                        size: 14,
                        onTap: () => _delete(context, ref, attachment),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

String _formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}
