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
import 'mobile_title_bar.dart';
import 'theme.dart';
import 'widgets.dart';

/// 服务器回收站里的看板。
///
/// Deck 的删除是软删除：看板只是被打上 `deletedAt`，列和卡片都还留着，
/// 所以放一个入口把它们列出来、能一键恢复，比只能看着它消失好得多。
///
/// 用整页而不是弹窗：手机上弹窗既挤又容易被键盘/手势打断，条目多了还得
/// 在小框里滚；跳页以后和「我的」里其他格子是同一种操作手感。
Future<void> openBoardTrash(BuildContext context) {
  return Navigator.of(context).push<void>(MaterialPageRoute(
    builder: (_) => const BoardTrashPage(),
  ));
}

class BoardTrashPage extends ConsumerStatefulWidget {
  const BoardTrashPage({super.key});

  @override
  ConsumerState<BoardTrashPage> createState() => _BoardTrashPageState();
}

class _BoardTrashPageState extends ConsumerState<BoardTrashPage> {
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
      if (!mounted) return;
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
    if (ok && mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(context.s.restoredBoard(board.title))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MobileTitleBar(
            title: context.s.boardTrash,
            leading: TitleBarAction(
              icon: Icons.arrow_back,
              tooltip: context.s.close,
              onTap: () => Navigator.of(context).pop(),
            ),
            actions: [
              TitleBarAction(
                icon: Icons.refresh,
                tooltip: context.s.refreshBoards,
                onTap: _load,
              ),
            ],
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _body(),
              ),
            ),
          ),
        ],
      ),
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
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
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
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: boards.length,
      itemBuilder: (context, index) {
        final board = boards[index];
        final deletedAt = board.deletedAt;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DeckSurface(
            radius: DeckRadius.md,
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 3,
                  height: 30,
                  decoration: BoxDecoration(
                    color: board.uiColor,
                    borderRadius: DeckRadius.xsAll,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 看板名不截断：回收站里最怕认错是哪一个。
                      Text(
                        board.title,
                        style: DeckText.body(color: DeckPalette.text),
                      ),
                      if (deletedAt != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            context.s.deletedAt(DateFormat.yMd(locale)
                                .add_Hm()
                                .format(deletedAt)),
                            style: DeckText.caption(color: DeckPalette.faint),
                          ),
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
          ),
        );
      },
    );
  }
}
