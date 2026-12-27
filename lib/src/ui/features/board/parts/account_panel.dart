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
        for (final a in accounts)
          PopupMenuItem<String>(
            value: 'account:${a.id}',
            height: 40,
            child: Row(
              children: [
                AccountAvatar(account: a, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        a.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: DeckType.body,
                          fontWeight: a.id == activeId
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: a.id == activeId
                              ? DeckPalette.accent
                              : DeckPalette.text,
                        ),
                      ),
                      Text(
                        '@ ${a.host}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: DeckType.micro, color: DeckPalette.faint),
                      ),
                    ],
                  ),
                ),
                if (a.id == activeId)
                  Icon(Icons.check, size: 15, color: DeckPalette.accent),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'add',
          height: 36,
          child: Row(
            children: [
              Icon(Icons.person_add_alt, size: 15, color: DeckPalette.text),
              const SizedBox(width: 10),
              Text(context.s.addAccount,
                  style: TextStyle(
                      fontSize: DeckType.body, color: DeckPalette.text)),
            ],
          ),
        ),
        if (account != null)
          PopupMenuItem<String>(
            value: 'remove',
            height: 36,
            child: Row(
              children: [
                Icon(Icons.delete_outline, size: 15, color: DeckPalette.danger),
                const SizedBox(width: 10),
                Text(context.s.deleteActiveAccount,
                    style: TextStyle(
                        fontSize: DeckType.body, color: DeckPalette.danger)),
              ],
            ),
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
    if (picked == 'remove' && account != null) {
      final ok = await confirm(
        context,
        title: context.s.removeAccountTitle(account!.label),
        detail: context.s.removeAccountDetail,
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
                ? AccountAvatar(account: account!, size: 26)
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
                AccountAvatar(account: account!, size: 26)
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
                          : '@ ${account!.host}',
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
