// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../sidebar.dart';

/// 底部账号区：一行账号 + 一行设置。
///
/// 账号这一行点开是账号菜单（切换 / 添加 / 删除都在里面），设置这一行点开
/// 才进设置页。以前两者合一，点账号会跳到一个整页的设置页，只想换账号
/// 得在两页之间来回；现在换账号是一步的事，设置是另一个明确的入口。
class AccountSwitcher extends ConsumerWidget {
  const AccountSwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(activeAccountProvider);

    // 账号和设置在底部同一行：左边是「我是谁 + 切换」，右边是齿轮。
    // 分成上下两行时，设置会看着像第三条导航，重心也散。
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
      child: Row(
        children: [
          Expanded(child: _AccountMenuButton(account: account)),
          Container(
            width: 1,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            color: DeckPalette.border,
          ),
          const _SettingsButton(),
        ],
      ),
    );
  }
}

/// 底部右侧的齿轮：进设置页。和账号行并排，不单独占一行。
class _SettingsButton extends ConsumerWidget {
  const _SettingsButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 许可协议 / 第三方组件挂在设置下面，进这俩二级面板时齿轮保持点亮。
    final view = ref.watch(panelViewProvider);
    final selected = view == PanelView.settings ||
        view == PanelView.licenses ||
        view == PanelView.thirdParty;
    return Tooltip(
      message: context.s.settings,
      child: Material(
        color: selected
            ? DeckPalette.accent.withValues(alpha: 0.12)
            : Colors.transparent,
        borderRadius: DeckRadius.smAll,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.smAll,
          onTap: () {
            ref.read(panelErrorProvider.notifier).state = null;
            ref.read(panelViewProvider.notifier).state = PanelView.settings;
            ref.read(sidebarDrawerProvider.notifier).state = false;
          },
          child: SizedBox(
            width: DeckSize.iconBtn,
            height: DeckSize.iconBtn,
            child: Icon(
              Icons.settings_outlined,
              size: 16,
              color: selected ? DeckPalette.accent : DeckPalette.sub,
            ),
          ),
        ),
      ),
    );
  }
}

/// 账号行：点一下弹账号菜单。菜单里就是「切换 / 添加 / 删除」三件事。
class _AccountMenuButton extends ConsumerWidget {
  const _AccountMenuButton({required this.account, this.compact = false});

  final DeckAccount? account;

  /// 图标条模式：只画头像，不带名字和箭头。
  final bool compact;

  Future<void> _openMenu(
    BuildContext context,
    WidgetRef ref,
    Offset globalPosition,
  ) async {
    final settings = ref.read(settingsProvider).valueOrNull;
    final accounts = settings?.accounts ?? const <DeckAccount>[];
    final activeId = ref.read(activeAccountProvider)?.id;

    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final size = overlay?.size ?? MediaQuery.sizeOf(context);
    final local = overlay?.globalToLocal(globalPosition) ?? globalPosition;

    final s = context.s;
    final servers = accounts.where((a) => !a.isLocal).toList();
    final locals = accounts.where((a) => a.isLocal).toList();
    final grouped = servers.isNotEmpty && locals.isNotEmpty;

    final picked = await showMenu<String>(
      context: context,
      color: DeckPalette.surfaceHi,
      // 账号区在底部：菜单往上弹，不然会超出窗口。
      position: RelativeRect.fromLTRB(
        local.dx,
        local.dy,
        size.width - local.dx,
        size.height - local.dy,
      ),
      items: [
        if (grouped) _MenuHeader(text: s.serverAccountsGroup),
        for (final a in servers) _AccountMenuItem(account: a, activeId: activeId),
        if (grouped) ...[
          const PopupMenuDivider(),
          _MenuHeader(text: s.localSpacesGroup),
        ],
        for (final a in locals) _AccountMenuItem(account: a, activeId: activeId),
        const PopupMenuDivider(),
        _ActionMenuItem(
          value: 'add',
          icon: Icons.person_add_alt,
          label: s.addAccount,
        ),
        _ActionMenuItem(
          value: 'add-local',
          icon: Icons.smartphone_outlined,
          label: s.createLocalSpace,
        ),
        if (account != null)
          _ActionMenuItem(
            value: 'remove',
            icon: Icons.delete_outline,
            label: s.deleteActiveAccount,
            danger: true,
          ),
      ],
    );
    if (picked == null || !context.mounted) return;

    if (picked.startsWith('account:')) {
      final id = picked.substring('account:'.length);
      if (id == activeId) return;
      await ref.read(accountActionsProvider).switchAccount(id);
      return;
    }
    if (picked == 'add') {
      if (isCompactWidth(context)) {
        // 窄屏：「我的 → 账号」页里那段表单直接展开。
        // settings 在窄屏落到 index 4，也就是「我的」。
        ref.read(addAccountRequestProvider.notifier).state = true;
        ref.read(panelViewProvider.notifier).state = PanelView.settings;
        ref.read(sidebarDrawerProvider.notifier).state = false;
        return;
      }
      // 宽屏：设置页里的账号块已去掉，添加账号走自己的弹窗，不切页。
      await showAddAccountDialog(context);
      return;
    }
    if (picked == 'add-local') {
      await showCreateLocalSpaceDialog(context);
      return;
    }
    if (picked == 'remove' && account != null) {
      final isLocal = account!.isLocal;
      final ok = await confirm(
        context,
        title: isLocal
            ? context.s.localSpaceDeleteTitle(account!.label)
            : context.s.removeAccountTitle(account!.label),
        detail: isLocal
            ? context.s.localSpaceDeleteDetail
            : context.s.removeAccountDetail,
        danger: true,
      );
      if (ok) {
        await ref.read(accountActionsProvider).removeAccount(account!.id);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> open(Offset position) => _openMenu(context, ref, position);

    if (compact) {
      return Tooltip(
        message: account?.label ?? context.s.notConnected,
        child: InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.mdAll,
          onTapDown: (d) => open(d.globalPosition),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: account != null
                ? AccountOrSpaceAvatar(account: account!, size: 26)
                : Icon(Icons.cloud_off_outlined,
                    size: 18, color: DeckPalette.faint),
          ),
        ),
      );
    }

    return Material(
      color: Colors.transparent,
      borderRadius: DeckRadius.mdAll,
      child: InkWell(
        mouseCursor: DeckCursor.click,
        borderRadius: DeckRadius.mdAll,
        onTapDown: (d) => open(d.globalPosition),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              if (account != null)
                AccountOrSpaceAvatar(account: account!, size: 26)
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
                          : (account!.isLocal
                              ? context.s.localBadge
                              : '@ ${account!.host}'),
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
              Icon(Icons.unfold_more, size: 15, color: DeckPalette.faint),
            ],
          ),
        ),
      ),
    );
  }
}

/// 菜单里不可点的分组标题（「服务器账号」「本机空间」）。
class _MenuHeader extends PopupMenuItem<String> {
  _MenuHeader({required String text})
      : super(
          enabled: false,
          height: 30,
          child: Text(
            text,
            style: TextStyle(
              fontSize: DeckType.micro,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
              color: DeckPalette.faint,
            ),
          ),
        );
}

/// 菜单底部的操作行（添加账号 / 新建空间 / 删除）。
class _ActionMenuItem extends PopupMenuItem<String> {
  _ActionMenuItem({
    required String value,
    required IconData icon,
    required String label,
    bool danger = false,
  }) : super(
          value: value,
          height: 36,
          child: Row(
            children: [
              Icon(icon,
                  size: 15,
                  color: danger ? DeckPalette.danger : DeckPalette.text),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  fontSize: DeckType.body,
                  color: danger ? DeckPalette.danger : DeckPalette.text,
                ),
              ),
            ],
          ),
        );
}

/// 账号切换菜单里的一行：头像 + 名称 + 服务器地址/本机说明 + 选中勾。
class _AccountMenuItem extends PopupMenuItem<String> {
  _AccountMenuItem({required DeckAccount account, required String? activeId})
      : super(
          value: 'account:${account.id}',
          height: 40,
          child: Builder(
            builder: (context) {
              final active = account.id == activeId;
              final subtitle = account.isLocal
                  ? context.s.localBadge
                  : '@ ${account.host}';
              return Row(
                children: [
                  AccountOrSpaceAvatar(account: account, size: 20),
                  const SizedBox(width: 8),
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
                            fontSize: DeckType.body,
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w400,
                            color: active
                                ? DeckPalette.accent
                                : DeckPalette.text,
                          ),
                        ),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: DeckType.micro,
                              color: DeckPalette.faint),
                        ),
                      ],
                    ),
                  ),
                  if (active)
                    Icon(Icons.check, size: 15, color: DeckPalette.accent),
                ],
              );
            },
          ),
        );
}
