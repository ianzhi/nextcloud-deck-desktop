// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:file_picker/file_picker.dart';
import 'package:flutter_nc_deck/src/core/comment_threads.dart';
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
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';
import 'package:flutter_nc_deck/src/ui/widgets/markdown_editor.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

part 'parts/comments_section.dart';
part 'parts/activity_section.dart';
part 'parts/assignees_section.dart';
part 'parts/attachments_section.dart';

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
  return showDeckDialog<void>(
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
    final caps = ref.watch(accountCapabilitiesProvider);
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
                  style: DeckText.label(
                      color: DeckPalette.text,
                      weight: FontWeight.w600),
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
                    const Padding(
                      padding: EdgeInsets.symmetric(
                          vertical: DeckSpace.md),
                      child: DeckHairline(),
                    ),
                    // 描述是 Markdown（Deck 网页端就是按 Markdown 存/渲染的），
                    // 这里给一个带工具条的编辑器，写的时候不用记语法。
                    MarkdownEditor(
                      controller: _description,
                      minLines: 6,
                      maxLines: 14,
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
                    if (caps.participants) ...[
                      const SizedBox(height: 10),
                      _AssigneesSection(board: widget.board, card: card),
                    ],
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
              if (caps.anyAttachments)
                _AttachmentsSection(board: widget.board, card: card),
              if (caps.comments) _CommentsSection(cardId: card.id),
              // 活动流是服务器协作记录，和成员/负责人同一能力位。
              if (caps.participants) _ActivitySection(cardId: card.id),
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
    // 卡片详情内部自带页头与页签，所以只借统一外壳（`DeckDialogShell`）的
    // 外框、圆角、描边和阴影，不再自己写一套 Dialog 尺寸。
    return DeckDialogShell(child: sheet);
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
