// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:flutter_nc_deck/src/core/local_store.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/card/card_detail.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 打开搜索面板；选中结果后跳到对应看板并直接展开那张卡片。
///
/// 搜索走本地缓存库（[DeckActions.searchLocal]），断网也能用，代价是只覆盖
/// 已经同步过的看板 —— 这一点写在面板底部，别让用户以为搜全了。
Future<void> showCardSearch(BuildContext context, WidgetRef ref) async {
  final hit = await showDialog<CardHit>(
    context: context,
    builder: (context) => const _SearchDialog(),
  );
  if (hit == null || !context.mounted) return;

  final actions = ref.read(deckActionsProvider);
  await actions.selectBoard(hit.boardId);
  final board = await ref.read(boardProvider.future);
  if (board == null || !context.mounted) return;
  DeckCard? card;
  for (final stack in board.stacks) {
    for (final candidate in stack.cards) {
      if (candidate.id == hit.card.id) card = candidate;
    }
  }
  if (card == null) return;
  await showCardDetail(context, board: board, card: card);
}

class _SearchDialog extends ConsumerStatefulWidget {
  const _SearchDialog();

  @override
  ConsumerState<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends ConsumerState<_SearchDialog> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  List<CardHit> _hits = const [];
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    if (query == _query) return;
    setState(() {
      _query = query;
      if (query.isEmpty) {
        _hits = const [];
        _searching = false;
      }
    });
    if (query.isEmpty) return;
    // 本地查询很快，防抖只为了一次按键不打一次 SQL。
    _debounce = Timer(const Duration(milliseconds: 140), () async {
      setState(() => _searching = true);
      final hits = await ref.read(deckActionsProvider).searchLocal(query);
      if (!mounted || query != _query) return;
      setState(() {
        _hits = hits;
        _searching = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 560;
    final groups = <String, List<CardHit>>{};
    for (final hit in _hits) {
      groups.putIfAbsent(hit.boardTitle, () => []).add(hit);
    }

    return Dialog(
      backgroundColor: DeckPalette.surface,
      insetPadding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 40,
        vertical: 60,
      ),
      shape: RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              DeckSpace.xl, DeckSpace.xl, DeckSpace.xl, DeckSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DeckField(
                      controller: _controller,
                      autofocus: true,
                      dense: true,
                      hint: context.s.searchHint,
                      prefixIcon: Icons.search,
                      onChanged: _onChanged,
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconBtn(
                    icon: Icons.close,
                    tooltip: context.s.close,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Flexible(
                child: _body(context, groups),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  context.s.searchHintDetail,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: DeckPalette.faint,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, Map<String, List<CardHit>> groups) {
    if (_query.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Text(
          context.s.searchEmptyHint,
          style: TextStyle(fontSize: DeckType.body, color: DeckPalette.sub),
        ),
      );
    }
    if (_searching) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 22),
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 1.8),
          ),
        ),
      );
    }
    if (_hits.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Text(
          context.s.searchNoResults,
          style: TextStyle(fontSize: DeckType.body, color: DeckPalette.sub),
        ),
      );
    }
    return ListView(
      shrinkWrap: true,
      children: [
        for (final entry in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Text(
              entry.key.isEmpty ? '—' : entry.key,
              style: TextStyle(
                fontSize: DeckType.caption,
                color: DeckPalette.faint,
              ),
            ),
          ),
          for (final hit in entry.value)
            InkWell(
              mouseCursor: DeckCursor.click,
              borderRadius: DeckRadius.smAll,
              onTap: () => Navigator.of(context).pop(hit),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hit.card.title,
                      style: TextStyle(
                        fontSize: DeckType.body,
                        color: DeckPalette.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hit.stackTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: DeckType.caption,
                        color: DeckPalette.faint,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}
