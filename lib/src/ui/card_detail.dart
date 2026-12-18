// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/models.dart';
import '../state/providers.dart';
import 'dialogs.dart';
import 'theme.dart';
import 'widgets.dart';
import 'design/components.dart';

/// 打开卡片详情（编辑标题 / 描述 / 到期日 / 标签 / 所属列，归档与删除）。
Future<void> showCardDetail(
  BuildContext context, {
  required DeckBoard board,
  required DeckCard card,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => CardDetailDialog(board: board, card: card),
  );
}

class CardDetailDialog extends ConsumerStatefulWidget {
  const CardDetailDialog({super.key, required this.board, required this.card});

  final DeckBoard board;
  final DeckCard card;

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
      title: _title.text.trim().isEmpty ? '（无标题）' : _title.text.trim(),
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
      title: '删除卡片「${card.title}」？',
      detail: '删除后无法恢复。若只是想收起来，用「归档」。',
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
    return Dialog(
      backgroundColor: DeckPalette.surface,
      insetPadding: const EdgeInsets.all(40),
      shape: RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 680),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 6),
              child: Row(
                children: [
                  Text(
                    '卡片',
                    style: TextStyle(
                      fontSize: DeckType.body,
                      fontWeight: FontWeight.w600,
                      color: DeckPalette.faint,
                    ),
                  ),
                  const Spacer(),
                  IconBtn(
                    icon: Icons.open_in_new,
                    tooltip: '在网页中打开',
                    onTap: _openWeb,
                  ),
                  IconBtn(
                    icon: Icons.close,
                    tooltip: '关闭',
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
              labelStyle:
                  const TextStyle(fontSize: DeckType.body, fontWeight: FontWeight.w600),
              unselectedLabelStyle: const TextStyle(fontSize: DeckType.body),
              tabs: [
                const Tab(height: 36, text: '详情'),
                Tab(
                  height: 36,
                  text: attachmentCount > 0 ? '附件 $attachmentCount' : '附件',
                ),
                Tab(
                  height: 36,
                  text: commentCount > 0 ? '评论 $commentCount' : '评论',
                ),
                const Tab(height: 36, text: '活动'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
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
                        hintText: '卡片标题',
                        hintStyle: TextStyle(color: DeckPalette.faint),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                    const Divider(height: 16),
                    DeckField(
                      controller: _description,
                      minLines: 5,
                      maxLines: 12,
                      hint: '描述（支持 Markdown，和网页端保持一致）',
                    ),
                    const SizedBox(height: 14),
                    _Row(
                      label: '所属列',
                      child: DropdownButton<int>(
                        value: _stackId,
                        isDense: true,
                        underline: const SizedBox.shrink(),
                        dropdownColor: DeckPalette.surfaceHi,
                        style: TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
                        items: [
                          for (final stack in stacks)
                            DropdownMenuItem(value: stack.id, child: Text(stack.title)),
                        ],
                        onChanged: (value) =>
                            setState(() => _stackId = value ?? _stackId),
                      ),
                    ),
                    _Row(
                      label: '到期日',
                      child: Row(
                        children: [
                          Text(
                            _due == null
                                ? '未设置'
                                : '${_due!.year}/${_due!.month}/${_due!.day}',
                            style: TextStyle(
                              fontSize: DeckType.body,
                              color: _due == null ? DeckPalette.faint : DeckPalette.text,
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: _pickDue,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 26),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              foregroundColor: DeckPalette.accent,
                              textStyle: const TextStyle(fontSize: DeckType.body),
                            ),
                            child: const Text('选择'),
                          ),
                          if (_due != null)
                            TextButton(
                              onPressed: () => setState(() => _due = null),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 26),
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                foregroundColor: DeckPalette.sub,
                                textStyle: const TextStyle(fontSize: DeckType.body),
                              ),
                              child: const Text('清除'),
                            ),
                        ],
                      ),
                    ),
                    _Row(
                      label: '状态',
                      child: Expanded(
                        child: Row(
                          children: [
                            _isDone
                                ? DoneChip(at: card.done ?? DateTime.now())
                                : Text(
                                    '未完成',
                                    style: TextStyle(
                                        fontSize: DeckType.body,
                                        color: DeckPalette.faint),
                                  ),
                            const Spacer(),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _isDone = !_isDone),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 26),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                foregroundColor:
                                    _isDone ? DeckPalette.sub : DeckPalette.ok,
                                textStyle:
                                    const TextStyle(fontSize: DeckType.body),
                              ),
                              child: Text(_isDone ? '取消完成' : '标记完成'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '颜色',
                      style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
                    ),
                    const SizedBox(height: 6),
                    _ColorPicker(
                      selected: _color,
                      onPick: (value) => setState(() => _color = value),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '标签',
                      style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
                    ),
                    const SizedBox(height: 6),
                    if (widget.board.labels.isEmpty)
                      Text(
                        '这个看板还没有标签，可在网页端创建。',
                        style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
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
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Row(
                children: [
                  IconBtn(
                    icon: Icons.archive_outlined,
                    tooltip: '归档卡片',
                    onTap: _busy ? null : _archive,
                  ),
                  IconBtn(
                    icon: Icons.delete_outline,
                    tooltip: '删除卡片',
                    color: DeckPalette.danger,
                    onTap: _busy ? null : _delete,
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text('取消',
                        style: TextStyle(fontSize: DeckType.body, color: DeckPalette.sub)),
                  ),
                  const SizedBox(width: 8),
                  PrimaryButton(label: '保存', onTap: _save, busy: _busy, dense: true),
                ],
              ),
            ),
          ],
        ),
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
              style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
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
      borderRadius: DeckRadius.smAll,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: label.uiColor.withOpacity(selected ? 0.32 : 0.1),
          borderRadius: DeckRadius.smAll,
          border: Border.all(
            color: label.uiColor.withOpacity(selected ? 0.9 : 0.35),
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
          borderRadius: DeckRadius.xlAll,
          onTap: () => onPick(null),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: DeckRadius.xlAll,
              border: Border.all(
                color: selected == null
                    ? DeckPalette.accent
                    : DeckPalette.border,
              ),
            ),
            child: Text(
              '无',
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
              borderRadius: DeckRadius.xlAll,
              onTap: () => onPick(hex),
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: _hexColor(hex),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected == hex
                        ? DeckPalette.text
                        : Colors.transparent,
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
  int _replyTo = 0;
  String? _replyName;
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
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

  Future<void> _delete(DeckComment comment) async {
    final ok = await confirm(
      context,
      title: '删除这条评论？',
      detail: comment.pending ? '这条评论还没发出去，删除后不会再同步。' : '删除后无法恢复。',
      danger: true,
    );
    if (!ok) return;
    await ref.read(deckActionsProvider).deleteComment(widget.cardId, comment);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(commentsProvider(widget.cardId));
    final comments = async.valueOrNull ?? const <DeckComment>[];
    final top = comments.where((c) => c.parentId == 0).toList();
    final replies = <int, List<DeckComment>>{};
    for (final c in comments.where((c) => c.parentId != 0)) {
      replies.putIfAbsent(c.parentId, () => []).add(c);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.mode_comment_outlined,
                  size: 13, color: DeckPalette.faint),
              const SizedBox(width: 6),
              Text(
                comments.isEmpty ? '评论' : '评论（${comments.length}）',
                style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
              ),
            ],
          ),
          if (async.hasError)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                async.error.toString(),
                style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
              ),
            ),
          const SizedBox(height: 8),
          for (final comment in top) ...[
            _CommentTile(
              comment: comment,
              onReply: () => setState(() {
                _replyTo = comment.id;
                _replyName = comment.actorDisplayName;
              }),
              onDelete: () => _delete(comment),
            ),
            for (final reply in replies[comment.id] ?? const <DeckComment>[])
              Padding(
                padding: const EdgeInsets.only(left: 20, top: 6),
                child: _CommentTile(
                  comment: reply,
                  onReply: null,
                  onDelete: () => _delete(reply),
                ),
              ),
          ],
          if (_replyName != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                children: [
                  Text('回复 @$_replyName',
                      style: TextStyle(
                          fontSize: DeckType.caption, color: DeckPalette.accent)),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => setState(() {
                      _replyTo = 0;
                      _replyName = null;
                    }),
                    child: Text('取消',
                        style: TextStyle(
                            fontSize: DeckType.caption, color: DeckPalette.faint)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          DeckField(
            controller: _controller,
            maxLines: 4,
            hint: '写下评论…',
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _sending ? null : _send,
              style: TextButton.styleFrom(
                foregroundColor: DeckPalette.accent,
                minimumSize: const Size(0, 28),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(fontSize: DeckType.body),
              ),
              child: Text(_sending ? '发送中…' : '发送'),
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
  });

  final DeckComment comment;
  final VoidCallback onDelete;
  final VoidCallback? onReply;

  @override
  Widget build(BuildContext context) {
    final name = comment.actorDisplayName.isEmpty ? '我' : comment.actorDisplayName;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 7, 4, 7),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi.withOpacity(0.7),
        borderRadius: DeckRadius.smAll,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 9,
            backgroundColor: DeckPalette.accent.withOpacity(0.25),
            child: Text(
              name.characters.first.toUpperCase(),
              style: TextStyle(fontSize: DeckType.micro, color: DeckPalette.text),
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
                      formatRelative(comment.createdAt),
                      style: TextStyle(
                          fontSize: DeckType.micro, color: DeckPalette.faint),
                    ),
                    if (comment.pending) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: DeckPalette.warn.withOpacity(0.16),
                          borderRadius: DeckRadius.xsAll,
                        ),
                        child: Text(
                          '待同步',
                          style: TextStyle(fontSize: DeckType.micro, color: DeckPalette.warn),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  comment.message,
                  style: TextStyle(
                      fontSize: DeckType.body, color: DeckPalette.text, height: 1.45),
                ),
              ],
            ),
          ),
          if (onReply != null)
            IconBtn(
              icon: Icons.reply,
              tooltip: '回复',
              size: 14,
              onTap: onReply,
            ),
          IconBtn(
            icon: Icons.close,
            tooltip: '删除评论',
            size: 14,
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}

/// 卡片的活动流（只读）。数据来自 Nextcloud 活动应用，需要联网。
class _ActivitySection extends ConsumerWidget {
  const _ActivitySection({required this.cardId});

  final int cardId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(activityProvider);
    final all = async.valueOrNull ?? const <DeckActivity>[];
    final mine = all.where((a) => a.card?.id == cardId).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.history, size: 13, color: DeckPalette.faint),
              const SizedBox(width: 6),
              Text('活动',
                  style:
                      TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint)),
              const Spacer(),
              IconBtn(
                icon: Icons.refresh,
                tooltip: '刷新活动',
                size: 13,
                onTap: () => ref.invalidate(activityProvider),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (async.isLoading && all.isEmpty)
            Text('读取中…',
                style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint))
          else if (async.hasError)
            Text(
              '活动需要联网（${async.error}）',
              style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
            )
          else if (mine.isEmpty)
            Text('这张卡片还没有活动记录。',
                style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint))
          else
            for (final item in mine.take(20))
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Icon(Icons.circle,
                          size: 5, color: DeckPalette.faint),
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
                      formatRelative(item.datetime),
                      style: TextStyle(
                          fontSize: DeckType.micro, color: DeckPalette.faint),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

/// 附件页：列表 + 打开 + 删除（上传仍在网页端做）。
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

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    DeckAttachment attachment,
  ) async {
    final ok = await confirm(
      context,
      title: '移除附件「${attachment.fileName}」？',
      detail: '只是把这个文件从卡片上摘下来，网盘里的文件不会被删除。',
      danger: true,
    );
    if (!ok) return;
    await ref.read(deckActionsProvider).deleteAttachment(board, card, attachment);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(attachmentsProvider(card.id));
    final items = async.valueOrNull ?? const <DeckAttachment>[];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                items.isEmpty ? '附件' : '附件（${items.length}）',
                style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
              ),
              const Spacer(),
              IconBtn(
                icon: Icons.refresh,
                tooltip: '刷新附件',
                size: 13,
                onTap: () => ref.invalidate(attachmentsProvider(card.id)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (async.isLoading && items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('读取中…',
                  style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint)),
            )
          else if (async.hasError)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: DeckPalette.surfaceHi,
                borderRadius: DeckRadius.smAll,
              ),
              child: Text(
                '读不到附件：${async.error}',
                style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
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
                    '这张卡片还没有附件。',
                    style: TextStyle(fontSize: DeckType.body, color: DeckPalette.sub),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Deck 的上传要选网盘文件，目前还在网页端添加：',
                    style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: () => _open(context, ref),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 26),
                      padding: EdgeInsets.zero,
                      foregroundColor: DeckPalette.accent,
                      textStyle: const TextStyle(fontSize: DeckType.caption),
                    ),
                    child: const Text('在网页端打开这张卡片'),
                  ),
                ],
              ),
            )
          else
            for (final attachment in items)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.fromLTRB(9, 7, 4, 7),
                decoration: BoxDecoration(
                  color: DeckPalette.surfaceHi.withOpacity(0.7),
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
                          Text(
                            attachment.fileName.isEmpty
                                ? '附件 #${attachment.id}'
                                : attachment.fileName,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: DeckType.body, color: DeckPalette.text),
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
                                  fontSize: DeckType.micro, color: DeckPalette.faint),
                            ),
                        ],
                      ),
                    ),
                    IconBtn(
                      icon: Icons.open_in_new,
                      tooltip: '在网页中打开',
                      size: 14,
                      onTap: () => _open(context, ref),
                    ),
                    IconBtn(
                      icon: Icons.close,
                      tooltip: '移除附件',
                      size: 14,
                      onTap: () => _delete(context, ref, attachment),
                    ),
                  ],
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
