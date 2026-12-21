// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../core/deck_client.dart';
import '../core/models.dart';
import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'design/components.dart';
import 'theme.dart';
import 'widgets.dart';

/// 服务器回收站里的看板。
///
/// Deck 的删除是软删除：看板只是被打上 `deletedAt`，列和卡片都还留着，
/// 所以放一个入口把它们列出来、能一键恢复，比只能看着它消失好得多。
Future<void> showBoardTrash(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _BoardTrashDialog(),
  );
}

class _BoardTrashDialog extends ConsumerStatefulWidget {
  const _BoardTrashDialog();

  @override
  ConsumerState<_BoardTrashDialog> createState() => _BoardTrashDialogState();
}

class _BoardTrashDialogState extends ConsumerState<_BoardTrashDialog> {
  List<DeckBoard>? _boards;
  String? _error;
  int? _restoring;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _boards = null;
    });
    final client = ref.read(deckClientProvider);
    if (client == null) {
      setState(() => _error = context.s.notConnected);
      return;
    }
    try {
      final boards = await client.fetchDeletedBoards();
      if (!mounted) return;
      setState(() => _boards = boards);
    } on DeckException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    }
  }

  Future<void> _restore(DeckBoard board) async {
    setState(() => _restoring = board.id);
    final ok = await ref.read(deckActionsProvider).restoreBoard(board);
    if (!mounted) return;
    setState(() {
      _restoring = null;
      if (ok) _boards = _boards?.where((b) => b.id != board.id).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return AlertDialog(
      backgroundColor: DeckPalette.surface,
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      title: Row(
        children: [
          Expanded(
            child: Text(
              context.s.boardTrash,
              style: DeckText.label(
                  color: DeckPalette.text, weight: FontWeight.w600),
            ),
          ),
          IconBtn(
            icon: Icons.refresh,
            tooltip: context.s.refreshBoards,
            size: 15,
            onTap: _load,
          ),
        ],
      ),
      content: SizedBox(
        width: 380,
        height: size.height.clamp(240.0, 420.0) * 0.62,
        child: _body(),
      ),
      actions: [
        DeckButton(
          label: context.s.close,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Widget _body() {
    final error = _error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            error,
            textAlign: TextAlign.center,
            style: DeckText.body(color: DeckPalette.danger),
          ),
        ),
      );
    }
    final boards = _boards;
    if (boards == null) {
      return const Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 1.8),
        ),
      );
    }
    if (boards.isEmpty) {
      return EmptyHint(
        icon: Icons.delete_outline,
        title: context.s.boardTrashEmpty,
        detail: context.s.boardTrashEmptyHint,
      );
    }
    final locale = Localizations.localeOf(context).toString();
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: boards.length,
      itemBuilder: (context, index) {
        final board = boards[index];
        final deletedAt = board.deletedAt;
        return Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 28,
                decoration:
                    BoxDecoration(color: board.uiColor, borderRadius: DeckRadius.xsAll),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      board.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckText.body(color: DeckPalette.text),
                    ),
                    if (deletedAt != null)
                      Text(
                        context.s.deletedAt(
                            DateFormat.yMd(locale).add_Hm().format(deletedAt)),
                        style:
                            DeckText.caption(color: DeckPalette.faint),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              DeckButton(
                label: context.s.restore,
                kind: DeckButtonKind.ghost,
                dense: true,
                busy: _restoring == board.id,
                onTap: _restoring == null ? () => _restore(board) : null,
              ),
            ],
          ),
        );
      },
    );
  }
}
