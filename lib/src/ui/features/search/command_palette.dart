// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/palette_query.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 命令面板的一次选择结果。面板只负责展示与键盘选择，跳转 / 落最近记录
/// 由 [handlePaletteSelection] 在面板关闭后统一处理（需要 BuildContext）。
sealed class PaletteSelection {
  const PaletteSelection();
}

class PaletteCardSelection extends PaletteSelection {
  const PaletteCardSelection(this.hit);
  final PaletteCardHit hit;
}

class PaletteBoardSelection extends PaletteSelection {
  const PaletteBoardSelection(this.hit);
  final PaletteBoardHit hit;
}

class PaletteRecentSelection extends PaletteSelection {
  const PaletteRecentSelection(this.entry);
  final RecentEntry entry;
}

class PaletteViewSelection extends PaletteSelection {
  const PaletteViewSelection(this.view);
  final PanelView view;
}

/// 打开命令面板，返回用户的选择；Esc / 点遮罩返回 null。
Future<PaletteSelection?> showCommandPalette(
  BuildContext context,
  WidgetRef ref,
) {
  final narrow = MediaQuery.sizeOf(context).width < 720;
  return showDialog<PaletteSelection>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (_) => _PaletteDialog(narrow: narrow),
  );
}

/// 执行面板选择：写最近记录、切看板 / 页面、展开卡片详情。
Future<void> handlePaletteSelection(
  BuildContext context,
  WidgetRef ref,
  PaletteSelection selection,
) async {
  final actions = ref.read(deckActionsProvider);

  Future<void> openCard(int boardId, int cardId) async {
    ref.read(panelViewProvider.notifier).state = PanelView.board;
    await actions.selectBoard(boardId);
    final board = await ref.read(boardRemoteProvider.future);
    if (board == null || !context.mounted) return;
    for (final stack in board.stacks) {
      for (final card in stack.cards) {
        if (card.id == cardId) {
          await showCardDetail(context, board: board, card: card);
          return;
        }
      }
    }
  }

  switch (selection) {
    case PaletteCardSelection(:final hit):
      await actions.pushRecentPalette(RecentEntry(
        kind: 'card',
        id: '${hit.card.id}',
        title: hit.card.title,
        subtitle: '${hit.boardTitle} / ${hit.stackTitle}',
        parentId: '${hit.boardId}',
      ));
      if (!context.mounted) return;
      await openCard(hit.boardId, hit.card.id);

    case PaletteBoardSelection(:final hit):
      await actions.pushRecentPalette(RecentEntry(
        kind: 'board',
        id: '${hit.id}',
        title: hit.title,
        subtitle: context.s.paletteBoardCards(hit.cardCount),
      ));
      ref.read(panelViewProvider.notifier).state = PanelView.board;
      await actions.selectBoard(hit.id);

    case PaletteRecentSelection(:final entry):
      switch (entry.kind) {
        case 'card':
          final boardId = int.tryParse(entry.parentId ?? '');
          final cardId = int.tryParse(entry.id);
          if (boardId != null && cardId != null) {
            await openCard(boardId, cardId);
          }
        case 'board':
          final boardId = int.tryParse(entry.id);
          if (boardId != null) {
            ref.read(panelViewProvider.notifier).state = PanelView.board;
            await actions.selectBoard(boardId);
          }
        default:
          break;
      }

    case PaletteViewSelection(:final view):
      ref.read(panelViewProvider.notifier).state = view;
  }
}

// ---------------------------------------------------------------------------
// 面板内部条目模型
// ---------------------------------------------------------------------------

sealed class _Entry {
  const _Entry();
}

class _CardEntry extends _Entry {
  const _CardEntry(this.hit);
  final PaletteCardHit hit;
}

class _BoardEntry extends _Entry {
  const _BoardEntry(this.hit);
  final PaletteBoardHit hit;
}

class _ViewEntry extends _Entry {
  const _ViewEntry(this.view, this.title, this.icon);
  final PanelView view;
  final String title;
  final IconData icon;
}

class _RecentEntryItem extends _Entry {
  const _RecentEntryItem(this.entry);
  final RecentEntry entry;
}

class _Section {
  const _Section(this.title, this.items);
  final String title;
  final List<_Entry> items;
}

class _PaletteDialog extends ConsumerStatefulWidget {
  const _PaletteDialog({required this.narrow});

  final bool narrow;

  @override
  ConsumerState<_PaletteDialog> createState() => _PaletteDialogState();
}

class _PaletteDialogState extends ConsumerState<_PaletteDialog> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ScrollController _scroll = ScrollController();
  final Map<int, GlobalKey> _rowKeys = {};

  Timer? _debounce;
  int _queryToken = 0;

  String _raw = '';
  PaletteQuery _query = const PaletteQuery();
  bool _loading = false;
  List<PaletteCardHit> _cards = const [];
  List<PaletteBoardHit> _boards = const [];
  List<RecentEntry> _recent = const [];
  int _active = 0;

  /// 最近一次 build 出的可选行，供 Enter 键在不重建的情况下取当前选中项。
  List<_Entry> _visibleEntries = const [];

  @override
  void initState() {
    super.initState();
    _loadRecent();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final recent = await ref.read(deckActionsProvider).readRecentPalette();
    if (!mounted) return;
    setState(() => _recent = recent);
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    setState(() => _raw = value);
    final text = value.trim();
    if (text.isEmpty) {
      _queryToken++;
      setState(() {
        _query = const PaletteQuery();
        _cards = const [];
        _boards = const [];
        _loading = false;
        _active = 0;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 120), () => _run(text));
  }

  Future<void> _run(String text) async {
    final query = parsePaletteQuery(text);
    if (query.isEmpty) {
      _queryToken++;
      setState(() {
        _query = query;
        _cards = const [];
        _boards = const [];
        _loading = false;
        _active = 0;
      });
      return;
    }
    final token = ++_queryToken;
    setState(() {
      _query = query;
      _loading = true;
      _active = 0;
    });
    final actions = ref.read(deckActionsProvider);
    final hasStruct = query.board != null ||
        query.stack != null ||
        query.labels.isNotEmpty ||
        query.due != null ||
        query.done != null;
    final keyword = query.terms.join(' ');

    final results = await Future.wait([
      actions.searchPaletteCards(query),
      (!hasStruct && keyword.isNotEmpty)
          ? actions.searchPaletteBoards(keyword)
          : Future.value(const <PaletteBoardHit>[]),
    ]);
    if (!mounted || token != _queryToken) return;
    setState(() {
      _cards = results[0] as List<PaletteCardHit>;
      _boards = results[1] as List<PaletteBoardHit>;
      _loading = false;
      _active = 0;
    });
  }

  void _move(int delta, int count) {
    if (count == 0) return;
    setState(() => _active = (_active + delta) % count);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _rowKeys[_active]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.3,
          duration: const Duration(milliseconds: 120),
        );
      }
    });
  }

  void _choose(_Entry entry) {
    final selection = switch (entry) {
      _CardEntry(:final hit) => PaletteCardSelection(hit),
      _BoardEntry(:final hit) => PaletteBoardSelection(hit),
      _RecentEntryItem(:final entry) => PaletteRecentSelection(entry),
      _ViewEntry(:final view) => PaletteViewSelection(view),
    };
    Navigator.of(context).pop(selection);
  }

  void _applySuggestion(String fragment) {
    final text = _controller.text;
    final lastSpace = text.lastIndexOf(RegExp(r'\s'));
    final prefix = lastSpace < 0 ? '' : text.substring(0, lastSpace + 1);
    final next = '$prefix$fragment ';
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    _focus.requestFocus();
    _onChanged(next);
  }

  List<String> _suggestions() {
    final t = _raw;
    final trimmedEnd = t.trimRight();
    final last =
        trimmedEnd.isEmpty ? '' : trimmedEnd.split(RegExp(r'\s+')).last;
    if (last.startsWith('due:')) {
      return const [
        'due:overdue',
        'due:today',
        'due:tomorrow',
        'due:week',
        'due:none',
      ];
    }
    if (last.startsWith('is:')) {
      return const ['is:open', 'is:done', 'is:archived', 'is:all'];
    }
    if (last.startsWith('label:') ||
        last.startsWith('board:') ||
        last.startsWith('stack:')) {
      return const [];
    }
    if (last.isNotEmpty && !last.contains(':')) {
      const keys = ['label:', 'due:', 'is:', 'board:', 'stack:'];
      final matches =
          keys.where((k) => k.startsWith(last.toLowerCase())).toList();
      if (matches.isNotEmpty) return matches;
    }
    return const [];
  }

  List<_ViewEntry> _allViews() {
    final s = context.s;
    return [
      _ViewEntry(PanelView.myDay, s.myDay, Icons.wb_sunny_outlined),
      _ViewEntry(
          PanelView.notifications, s.notifications, Icons.notifications_none),
      _ViewEntry(PanelView.trash, s.boardTrash, Icons.delete_outline),
      _ViewEntry(PanelView.settings, s.settings, Icons.settings_outlined),
      _ViewEntry(PanelView.logs, s.logViewLabel, Icons.article_outlined),
    ];
  }

  List<_ViewEntry> _filteredViews() {
    final keyword = _raw.trim().toLowerCase();
    if (keyword.isEmpty || _hasStructFilter) return const [];
    final terms = _query.terms.map((t) => t.toLowerCase()).toList();
    bool match(String title) {
      final lower = title.toLowerCase();
      if (terms.isEmpty) return lower.contains(keyword);
      return terms.every((w) => lower.contains(w));
    }

    return _allViews().where((v) => match(v.title)).toList();
  }

  bool get _hasStructFilter =>
      _query.board != null ||
      _query.stack != null ||
      _query.labels.isNotEmpty ||
      _query.due != null ||
      _query.done != null;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final narrow = widget.narrow;
    final suggestions = _suggestions();

    final sections = <_Section>[];
    if (_raw.trim().isEmpty) {
      if (_recent.isNotEmpty) {
        sections.add(_Section(
          s.paletteRecent,
          [for (final e in _recent) _RecentEntryItem(e)],
        ));
      }
      sections.add(_Section(s.paletteGroupCommands, _allViews()));
    } else if (!_query.isEmpty) {
      if (_boards.isNotEmpty) {
        sections.add(_Section(
          s.paletteGroupBoards,
          [for (final b in _boards) _BoardEntry(b)],
        ));
      }
      if (_cards.isNotEmpty) {
        sections.add(_Section(
          s.paletteGroupCards,
          [for (final c in _cards) _CardEntry(c)],
        ));
      }
      final views = _filteredViews();
      if (views.isNotEmpty) {
        sections.add(_Section(s.paletteGroupCommands, views));
      }
    }

    final entries = <_Entry>[
      for (final sec in sections) ...sec.items,
    ];
    _visibleEntries = entries;
    if (_active >= entries.length) _active = 0;

    final maxHeight = narrow
        ? MediaQuery.sizeOf(context).height * 0.94
        : MediaQuery.sizeOf(context).height * 0.72;

    return Dialog(
      backgroundColor: Colors.transparent,
      alignment: narrow ? Alignment.center : Alignment.topCenter,
      insetPadding: narrow
          ? const EdgeInsets.all(8)
          : const EdgeInsets.fromLTRB(40, 42, 40, 40),
      child: Focus(
        autofocus: true,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                _move(1, entries.length),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                _move(-1, entries.length),
            const SingleActivator(LogicalKeyboardKey.escape): () =>
                Navigator.of(context).pop(),
          },
          child: Container(
            width: narrow ? double.infinity : 640,
            constraints: BoxConstraints(maxHeight: maxHeight),
            decoration: BoxDecoration(
              color: DeckPalette.surface,
              borderRadius: BorderRadius.circular(DeckRadius.lg + 4),
              border: Border.all(color: DeckPalette.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 36,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSearchField(),
                if (_raw.trim().isNotEmpty && suggestions.isNotEmpty)
                  _buildSuggestions(suggestions),
                Flexible(child: _buildBody(sections, entries.length)),
                _buildFooter(narrow),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField() {
    final s = context.s;
    return Padding(
      padding: const EdgeInsets.fromLTRB(DeckSpace.xxl, DeckSpace.md,
          DeckSpace.md, DeckSpace.md),
      child: Row(
        children: [
          Icon(Icons.search, size: 20, color: DeckPalette.faint),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              autofocus: true,
              style: TextStyle(fontSize: DeckType.title, color: DeckPalette.text),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: s.paletteHint,
                hintStyle:
                    TextStyle(fontSize: DeckType.title, color: DeckPalette.faint),
              ),
              onChanged: _onChanged,
              onSubmitted: (_) {
                if (_active >= 0 && _active < _visibleEntries.length) {
                  _choose(_visibleEntries[_active]);
                }
              },
            ),
          ),
          if (_loading)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 1.8),
            )
          else if (!widget.narrow)
            const _KeyCap(label: 'ESC'),
        ],
      ),
    );
  }

  // onSubmitted 直接使用 build 时缓存的 [_visibleEntries]。

  Widget _buildSuggestions(List<String> suggestions) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, 0, DeckSpace.xxl, DeckSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.s.paletteSyntaxTitle,
            style: TextStyle(
                fontSize: DeckType.micro, color: DeckPalette.faint),
          ),
          const SizedBox(height: DeckSpace.sm),
          Wrap(
            spacing: DeckSpace.sm,
            runSpacing: DeckSpace.sm,
            children: [
              for (final f in suggestions)
                InkWell(
                  borderRadius: BorderRadius.circular(DeckRadius.sm),
                  onTap: () => _applySuggestion(f),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: DeckSpace.md, vertical: DeckSpace.xs),
                    decoration: BoxDecoration(
                      color: DeckPalette.pill,
                      borderRadius: BorderRadius.circular(DeckRadius.sm),
                    ),
                    child: Text(
                      f,
                      style: TextStyle(
                        fontSize: DeckType.caption,
                        color: DeckPalette.sub,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBody(List<_Section> sections, int count) {
    final s = context.s;
    if (_raw.trim().isNotEmpty && _query.isEmpty) {
      // 类似 `label:` 还没输值的中间态：候选 chips 已经贴在输入框下方，
      // 不再用居中大字占地方；没有候选时给一句可搜索范围说明。
      if (_suggestions().isNotEmpty) {
        return const SizedBox(height: 20);
      }
      return _HintBox(text: s.searchEmptyHint);
    }
    if (count == 0) {
      if (_loading) return const SizedBox(height: 120);
      return _HintBox(text: s.paletteNoResults);
    }

    var flatIndex = 0;
    return ListView(
      controller: _scroll,
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.md, 0, DeckSpace.md, DeckSpace.md),
      children: [
        for (final section in sections) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
                DeckSpace.md, DeckSpace.md, DeckSpace.md, DeckSpace.xs),
            child: Text(
              section.title,
              style: TextStyle(
                fontSize: DeckType.caption,
                color: DeckPalette.faint,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final entry in section.items)
            _buildRow(entry, flatIndex++, count),
        ],
      ],
    );
  }

  Widget _buildRow(_Entry entry, int index, int count) {
    final active = index == _active;
    _rowKeys[index] ??= GlobalKey();
    final key = _rowKeys[index]!;

    return switch (entry) {
      _CardEntry(:final hit) => _CardRow(
          key: key,
          hit: hit,
          active: active,
          terms: _query.terms,
          onHover: () => setState(() => _active = index),
          onTap: () => _choose(entry),
        ),
      _BoardEntry(:final hit) => _IconRow(
          key: key,
          icon: Icons.dashboard_outlined,
          title: hit.title,
          subtitle: context.s.paletteBoardCards(hit.cardCount),
          active: active,
          onHover: () => setState(() => _active = index),
          onTap: () => _choose(entry),
        ),
      _ViewEntry(:final title, :final icon) => _IconRow(
          key: key,
          icon: icon,
          title: title,
          active: active,
          onHover: () => setState(() => _active = index),
          onTap: () => _choose(entry),
        ),
      _RecentEntryItem(entry: final recent) => _IconRow(
          key: key,
          icon: recent.kind == 'board'
              ? Icons.dashboard_outlined
              : Icons.history,
          title: recent.title,
          subtitle: recent.subtitle,
          active: active,
          onHover: () => setState(() => _active = index),
          onTap: () => _choose(entry),
        ),
    };
  }

  Widget _buildFooter(bool narrow) {
    final s = context.s;
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: DeckSpace.xxl, vertical: DeckSpace.md),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: DeckPalette.divider)),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined,
              size: 13, color: DeckPalette.faint),
          const SizedBox(width: DeckSpace.xs),
          Expanded(
            child: Text(
              s.paletteLocalOnly,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: DeckType.micro, color: DeckPalette.faint),
            ),
          ),
          if (!narrow)
            Text(
              s.paletteFooterHint,
              style: TextStyle(
                  fontSize: DeckType.micro, color: DeckPalette.faint),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 行组件
// ---------------------------------------------------------------------------

class _CardRow extends StatelessWidget {
  const _CardRow({
    super.key,
    required this.hit,
    required this.active,
    required this.terms,
    required this.onHover,
    required this.onTap,
  });

  final PaletteCardHit hit;
  final bool active;
  final List<String> terms;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final card = hit.card;
    final now = DateTime.now();
    final done = card.done != null;
    final overdue = !done &&
        card.dueDate != null &&
        card.dueDate!.isBefore(now);

    final Color leadingColor = done
        ? DeckPalette.ok
        : overdue
            ? DeckPalette.danger
            : DeckPalette.faint;
    final IconData leadingIcon = done
        ? Icons.check_circle_outline
        : overdue
            ? Icons.error_outline
            : Icons.crop_square;

    return _RowShell(
      active: active,
      onHover: onHover,
      onTap: onTap,
      child: Row(
        children: [
          Icon(leadingIcon, size: 18, color: leadingColor),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  _highlight(card.title, terms),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        hit.boardTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: DeckType.caption,
                            color: DeckPalette.faint),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: DeckSpace.xs),
                      child: Text('·',
                          style: TextStyle(
                              fontSize: DeckType.caption,
                              color: DeckPalette.faint)),
                    ),
                    Flexible(
                      child: Text(
                        hit.stackTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: DeckType.caption,
                            color: DeckPalette.faint),
                      ),
                    ),
                    if (hit.matchedComment) ...[
                      const SizedBox(width: DeckSpace.md),
                      _MiniTag(
                        icon: Icons.chat_bubble_outline,
                        label: s.paletteCommentTag,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (card.dueDate != null) ...[
            const SizedBox(width: DeckSpace.md),
            Text(
              '${card.dueDate!.month}/${card.dueDate!.day}',
              style: TextStyle(
                fontSize: DeckType.caption,
                color: overdue ? DeckPalette.danger : DeckPalette.faint,
              ),
            ),
          ],
        ],
      ),
    );
  }

  InlineSpan _highlight(String text, List<String> terms) {
    final base = TextStyle(fontSize: DeckType.label, color: DeckPalette.text);
    final valid = terms
        .where((t) => t.trim().length >= 2 && !t.contains(':'))
        .map((t) => t.toLowerCase())
        .toList();
    if (valid.isEmpty) return TextSpan(text: text, style: base);

    final lower = text.toLowerCase();
    final spans = <TextSpan>[];
    var i = 0;
    while (i < text.length) {
      int? hitStart;
      String? hitWord;
      for (final w in valid) {
        final idx = lower.indexOf(w, i);
        if (idx >= 0 && (hitStart == null || idx < hitStart)) {
          hitStart = idx;
          hitWord = w;
        }
      }
      if (hitStart == null) {
        spans.add(TextSpan(text: text.substring(i), style: base));
        break;
      }
      if (hitStart > i) {
        spans.add(TextSpan(text: text.substring(i, hitStart), style: base));
      }
      final end = hitStart + hitWord!.length;
      spans.add(TextSpan(
        text: text.substring(hitStart, end),
        style: base.copyWith(
            color: DeckPalette.accent, fontWeight: FontWeight.w600),
      ));
      i = end;
    }
    return TextSpan(children: spans);
  }
}

class _IconRow extends StatelessWidget {
  const _IconRow({
    super.key,
    required this.icon,
    required this.title,
    required this.active,
    required this.onHover,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool active;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _RowShell(
      active: active,
      onHover: onHover,
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, size: 18, color: DeckPalette.sub),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: DeckType.label, color: DeckPalette.text),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: DeckType.caption,
                        color: DeckPalette.faint),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RowShell extends StatelessWidget {
  const _RowShell({
    required this.active,
    required this.onHover,
    required this.onTap,
    required this.child,
  });

  final bool active;
  final VoidCallback onHover;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => onHover(),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
              horizontal: DeckSpace.md, vertical: DeckSpace.md + 2),
          margin: const EdgeInsets.symmetric(vertical: 1),
          decoration: BoxDecoration(
            color: active ? DeckPalette.surfaceHi : Colors.transparent,
            borderRadius: BorderRadius.circular(DeckRadius.md),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: DeckSpace.sm, vertical: 1),
      decoration: BoxDecoration(
        color: DeckPalette.pill,
        borderRadius: BorderRadius.circular(DeckRadius.xs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: DeckPalette.faint),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(fontSize: DeckType.micro, color: DeckPalette.sub),
          ),
        ],
      ),
    );
  }
}

class _KeyCap extends StatelessWidget {
  const _KeyCap({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: DeckSpace.sm, vertical: DeckSpace.xs),
      decoration: BoxDecoration(
        border: Border.all(color: DeckPalette.border),
        borderRadius: BorderRadius.circular(DeckRadius.xs),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: DeckType.micro, color: DeckPalette.faint),
      ),
    );
  }
}

class _HintBox extends StatelessWidget {
  const _HintBox({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: DeckType.body, color: DeckPalette.faint),
        ),
      ),
    );
  }
}
