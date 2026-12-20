// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'avatar.dart';
import 'theme.dart';
import 'widgets.dart';
import 'design/components.dart';

/// 左侧看板列表。Deck 的一级对象就是 Board，这里就是全部看板。
class Sidebar extends ConsumerStatefulWidget {
  const Sidebar({super.key, this.width = 236});

  /// 分栏里固定 236；窄屏抽屉里给 [double.infinity]，铺满抽屉宽度。
  final double width;

  @override
  ConsumerState<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends ConsumerState<Sidebar> {
  bool _creating = false;
  final TextEditingController _controller = TextEditingController();
  final FocusNode _createFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    // 和看板列一样：失焦且没内容就收起，别一直挂着一个输入框。
    _createFocus.addListener(() {
      if (!_createFocus.hasFocus &&
          _creating &&
          _controller.text.trim().isEmpty) {
        setState(() => _creating = false);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _createFocus.dispose();
    super.dispose();
  }

  void _cancelCreate() {
    _createFocus.unfocus();
    if (_creating) setState(() => _creating = false);
  }

  Future<void> _create() async {
    final title = _controller.text.trim();
    if (title.isEmpty) {
      setState(() => _creating = false);
      return;
    }
    await ref.read(deckActionsProvider).createBoard(title);
    if (!mounted) return;
    _controller.clear();
    setState(() => _creating = false);
  }

  @override
  Widget build(BuildContext context) {
    final boardsAsync = ref.watch(boardsProvider);
    final selected = ref.watch(currentBoardIdProvider);

    return Container(
      width: widget.width,
      color: DeckPalette.surface.withOpacity(0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 8, 6),
            child: Row(
              children: [
                Text(
                  context.s.boards,
                  style: TextStyle(
                    fontSize: DeckType.label,
                    fontWeight: FontWeight.w700,
                    color: DeckPalette.text,
                  ),
                ),
                const SizedBox(width: 6),
                boardsAsync.maybeWhen(
                  data: (boards) => Text(
                    '${boards.length}',
                    style: TextStyle(
                        fontSize: DeckType.caption, color: DeckPalette.faint),
                  ),
                  orElse: () => const SizedBox.shrink(),
                ),
                const Spacer(),
                IconBtn(
                  icon: Icons.refresh,
                  tooltip: context.s.refreshBoards,
                  onTap: () async {
                    ref.read(panelErrorProvider.notifier).state = null;
                    await ref.read(syncControllerProvider.notifier).flush();
                    ref.invalidate(boardsProvider);
                    ref.invalidate(boardProvider);
                  },
                ),
                IconBtn(
                  icon: Icons.add,
                  tooltip: context.s.newBoard,
                  onTap: () => setState(() => _creating = !_creating),
                ),
              ],
            ),
          ),
          if (_creating)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape):
                      _cancelCreate,
                },
                child: DeckField(
                  controller: _controller,
                  focusNode: _createFocus,
                  autofocus: true,
                  dense: true,
                  hint: context.s.newBoardHint,
                  onSubmitted: (_) => _create(),
                ),
              ),
            ),
          Expanded(
            child: boardsAsync.when(
              loading: () => const Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 1.8),
                ),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  '$e',
                  style: TextStyle(
                      fontSize: DeckType.caption, color: DeckPalette.danger),
                ),
              ),
              data: (boards) {
                if (boards.isEmpty) {
                  return EmptyHint(
                    icon: Icons.dashboard_outlined,
                    title: context.s.boardsEmpty,
                    detail: context.s.boardsEmptyHint,
                  );
                }
                return ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  itemCount: boards.length,
                  itemBuilder: (context, index) => _BoardTile(
                    board: boards[index],
                    selected: boards[index].id == selected,
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          const AccountSwitcher(),
        ],
      ),
    );
  }
}

/// 底部账号区：头像 + 名称 + 服务器，点开就是账号切换菜单。
class AccountSwitcher extends ConsumerWidget {
  const AccountSwitcher({super.key});

  Future<void> _openMenu(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(settingsProvider).valueOrNull;
    if (settings == null || !settings.hasAccounts) return;
    final activeId = settings.active?.id;

    final box = context.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (box == null || overlay == null) return;
    final position = RelativeRect.fromRect(
      Rect.fromPoints(
        box.localToGlobal(Offset.zero, ancestor: overlay),
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );

    final items = <PopupMenuEntry<String>>[
      for (final account in settings.accounts)
        PopupMenuItem<String>(
          value: 'switch:${account.id}',
          height: 48,
          child: Row(
            children: [
              AccountAvatar(account: account, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      account.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: DeckType.body, color: DeckPalette.text),
                    ),
                    Text(
                      account.host,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: DeckType.micro, color: DeckPalette.faint),
                    ),
                  ],
                ),
              ),
              if (account.id == activeId)
                Icon(Icons.check, size: 15, color: DeckPalette.accent),
            ],
          ),
        ),
      const PopupMenuDivider(),
      PopupMenuItem<String>(
        value: 'add',
        height: 40,
        child: Row(
          children: [
            Icon(Icons.person_add_alt_1_outlined,
                size: 15, color: DeckPalette.sub),
            const SizedBox(width: 10),
            Text(context.s.addAccount,
                style: TextStyle(
                    fontSize: DeckType.body, color: DeckPalette.text)),
          ],
        ),
      ),
      PopupMenuItem<String>(
        value: 'manage',
        height: 40,
        child: Row(
          children: [
            Icon(Icons.manage_accounts_outlined,
                size: 15, color: DeckPalette.sub),
            const SizedBox(width: 10),
            Text(context.s.manageAccounts,
                style: TextStyle(
                    fontSize: DeckType.body, color: DeckPalette.text)),
          ],
        ),
      ),
    ];

    final choice = await showMenu<String>(
      context: context,
      position: position,
      color: DeckPalette.surfaceHi,
      shape: RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
      items: items,
    );
    if (choice == null) return;

    if (choice == 'add') {
      ref.read(addAccountRequestProvider.notifier).state = true;
      ref.read(panelViewProvider.notifier).state = PanelView.settings;
      ref.read(panelErrorProvider.notifier).state = null;
      return;
    }
    if (choice == 'manage') {
      ref.read(panelViewProvider.notifier).state = PanelView.settings;
      return;
    }
    if (choice.startsWith('switch:')) {
      await ref
          .read(accountActionsProvider)
          .switchAccount(choice.substring('switch:'.length));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(activeAccountProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 4, 8),
      child: Material(
        color: Colors.transparent,
        borderRadius: DeckRadius.mdAll,
        child: InkWell(
          borderRadius: DeckRadius.mdAll,
          onTap: () => _openMenu(context, ref),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Row(
              children: [
                if (account != null)
                  AccountAvatar(account: account, size: 26)
                else
                  Icon(Icons.cloud_off_outlined,
                      size: 16, color: DeckPalette.faint),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        account?.label ?? context.s.notConnected,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: DeckType.body,
                          fontWeight: FontWeight.w600,
                          color: DeckPalette.text,
                        ),
                      ),
                      Text(
                        account == null
                            ? context.s.tapToConnect
                            : '@ ${account.host}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: DeckType.micro,
                          color: DeckPalette.faint,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.unfold_more, size: 14, color: DeckPalette.faint),
                IconBtn(
                  icon: Icons.settings_outlined,
                  tooltip: context.s.accountAndSettings,
                  onTap: () => ref.read(panelViewProvider.notifier).state =
                      PanelView.settings,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BoardTile extends ConsumerWidget {
  const _BoardTile({required this.board, required this.selected});

  final DeckBoard board;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected
            ? DeckPalette.accent.withOpacity(0.16)
            : Colors.transparent,
        borderRadius: DeckRadius.smAll,
        child: InkWell(
          borderRadius: DeckRadius.smAll,
          onTap: () {
            ref.read(deckActionsProvider).selectBoard(board.id);
            // 手机上选完看板就把抽屉收起来，别挡着列。
            ref.read(sidebarDrawerProvider.notifier).state = false;
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 16,
                  decoration: BoxDecoration(
                    color: board.uiColor,
                    borderRadius: DeckRadius.xsAll,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    board.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.body,
                      color: selected ? DeckPalette.text : DeckPalette.sub,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
                if (board.archived)
                  Icon(Icons.archive_outlined,
                      size: 12, color: DeckPalette.faint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
