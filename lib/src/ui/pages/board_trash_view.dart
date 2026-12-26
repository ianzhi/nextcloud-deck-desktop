// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/deck_client.dart';
import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// 服务器回收站里的看板。
///
/// Deck 的删除是软删除：看板只是被打上 `deletedAt`，列和卡片都还留着，
/// 所以放一个入口把它们列出来、能一键恢复，比只能看着它消失好得多。
///
/// 它是侧栏里的一种视图（和「我的一天」「通知」并列），不是单独一页：
/// 桌面上点进去只换右侧内容，左侧侧栏一直挂着，不必按返回退出来。
class BoardTrashView extends ConsumerStatefulWidget {
  const BoardTrashView({super.key});

  @override
  ConsumerState<BoardTrashView> createState() => _BoardTrashViewState();
}

class _BoardTrashViewState extends ConsumerState<BoardTrashView> {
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
    final compact = isCompactWidth(context);
    final body = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            DeckSpace.xxl, DeckSpace.md, DeckSpace.xxl, 0),
        child: _body(),
      ),
    );
    // 窄屏走 MobileTitleBar（24 号 TitleBarAction），宽屏走 DeckPageHeader
    // （16 号 IconBtn），两边各自用对应的组件，别混用。
    final actions = <Widget>[
      TitleBarAction(
        icon: Icons.refresh,
        tooltip: context.s.refreshBoards,
        onTap: _load,
      ),
    ];

    if (compact) {
      return Column(
        children: [
          MobileTitleBar(
            title: context.s.boardTrash,
            leading: TitleBarAction(
              icon: Icons.menu,
              tooltip: context.s.boards,
              color: DeckPalette.text,
              onTap: () => ref.read(sidebarDrawerProvider.notifier).state =
                  !ref.read(sidebarDrawerProvider),
            ),
            actions: actions,
          ),
          Expanded(child: body),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 页头跟内容一起受「内容宽度」约束：定了宽，标题和列表左边缘才对得上。
        DeckPageWidth(
          child: DeckPageHeader(
            title: context.s.boardTrash,
            subtitle: null,
            leading: Icon(Icons.delete_outline, size: 16, color: DeckPalette.accent),
            padding: const EdgeInsets.fromLTRB(DeckSpace.xxl, 0, DeckSpace.xxl, 0),
            actions: [
              IconBtn(
                icon: Icons.refresh,
                tooltip: context.s.refreshBoards,
                onTap: _load,
              ),
            ],
          ),
        ),
        Expanded(child: body),
      ],
    );
  }

  Widget _body() {
    final error = _error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(DeckSpace.xxl),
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
    return DeckPageWidth(
      child: ListView.builder(
        padding: DeckSpace.listPage.copyWith(top: 0),
        itemCount: boards.length,
        itemBuilder: (context, index) {
          final board = boards[index];
          final deletedAt = board.deletedAt;
          return Padding(
            padding: const EdgeInsets.only(bottom: DeckSpace.md),
            child: DeckSurface(
              radius: DeckRadius.md,
              padding: DeckSpace.row,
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
      ),
    );
  }
}
