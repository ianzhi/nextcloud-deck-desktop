// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../../me_view.dart';

/// 账号管理：切换、删除、添加（浏览器授权为主，手动应用密码兜底）。
class MeAccountsPage extends ConsumerStatefulWidget {
  const MeAccountsPage({super.key, this.startAdding = false});

  /// 从「添加账号…」进来时直接展开表单。
  final bool startAdding;

  @override
  ConsumerState<MeAccountsPage> createState() => _MeAccountsPageState();
}

class _MeAccountsPageState extends ConsumerState<MeAccountsPage> {
  late final LoginController _login = LoginController(
    onLogin: (creds) async {
      await ref.read(accountActionsProvider).addFromLogin(creds);
      if (!mounted) return;
      setState(() => _adding = false);
    },
    onManual: ({
      required String baseUrl,
      required String username,
      required String appPassword,
    }) async {
      await ref.read(accountActionsProvider).addAccount(
            baseUrl: baseUrl,
            username: username,
            appPassword: appPassword,
          );
      if (!mounted) return;
      setState(() => _adding = false);
    },
  );

  late bool _adding = widget.startAdding;

  @override
  void initState() {
    super.initState();
    _login.addListener(_onChanged);
  }

  @override
  void dispose() {
    _login.removeListener(_onChanged);
    _login.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _startAdding() {
    _login.reset();
    setState(() => _adding = true);
  }

  void _cancelAdding() {
    _login.reset();
    setState(() => _adding = false);
  }

  Future<void> _remove(DeckAccount account) async {
    final isLocal = account.isLocal;
    final ok = await confirm(
      context,
      title: isLocal
          ? context.s.localSpaceDeleteTitle(account.label)
          : context.s.removeAccountTitle(account.label),
      detail: isLocal
          ? context.s.localSpaceDeleteDetail
          : context.s.removeAccountDetail,
      danger: true,
    );
    if (!ok) return;
    await ref.read(accountActionsProvider).removeAccount(account.id);
  }

  /// 退出但保留本机数据（确认与执行复用账号菜单的同一份 helper）。
  Future<void> _detach(DeckAccount account) =>
      detachAccountWithConfirm(context, ref, account);

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final accounts = settings?.accounts ?? const <DeckAccount>[];
    final activeId = settings?.active?.id;
    // 待发数只对当前账号走实时同步状态；其余账号不为此逐个打开数据库，
    // 它们的「待重连」副标题只提示保留在本机，切过去后自然显示准确计数。
    final activePending = ref.watch(syncControllerProvider).pending;

    return _MePage(
      title: context.s.accounts,
      children: [
        for (final account in accounts) ...[
          AccountRow(
            account: account,
            active: account.id == activeId,
            pendingCount: account.id == activeId ? activePending : null,
            onSwitch: () =>
                ref.read(accountActionsProvider).switchAccount(account.id),
            onRemove: () => _remove(account),
            onDetach: () => _detach(account),
            onRelogin: () => showReloginDialog(context, account),
            onSync: () => ref.read(syncControllerProvider.notifier).syncNow(),
          ),
          const SizedBox(height: 8),
        ],
        if (_adding) ...[
          const SizedBox(height: 4),
          LoginPanel(login: _login, dense: true),
          const SizedBox(height: DeckSpace.md),
          Align(
            alignment: Alignment.centerLeft,
            child: DeckButton(
              label: context.s.cancel,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: _cancelAdding,
            ),
          ),
        ] else
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DeckButton(
                label: context.s.addAccount,
                icon: Icons.add,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: _startAdding,
              ),
              const SizedBox(height: 8),
              DeckButton(
                label: context.s.createLocalSpace,
                icon: Icons.smartphone_outlined,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: () => showCreateLocalSpaceDialog(context),
              ),
            ],
          ),
        const SizedBox(height: 14),
        Text(
          context.s.settingsIntro,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.5),
        ),
      ],
    );
  }
}
