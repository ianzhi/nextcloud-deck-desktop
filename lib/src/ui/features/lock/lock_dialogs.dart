// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/lock_password.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/lock_controller.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';

/// 账号密码强行解锁。返回 true 表示这次真的解开了。
///
/// 这条入口的意义：锁屏密码是这台机器自己的锁，忘了它就进不去；账号密码
/// 是服务器那把钥匙，本来就在手上（而且本机也存着应用密码），所以它能兜底。
Future<bool> showLockAccountDialog(BuildContext context, WidgetRef ref) async {
  final done = await showDeckDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const _LockAccountDialog(),
  );
  return done ?? false;
}

class _LockAccountDialog extends ConsumerStatefulWidget {
  const _LockAccountDialog();

  @override
  ConsumerState<_LockAccountDialog> createState() => _LockAccountDialogState();
}

class _LockAccountDialogState extends ConsumerState<_LockAccountDialog> {
  final TextEditingController _password = TextEditingController();
  String? _accountId;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider).valueOrNull;
    final active = ref.read(activeAccountProvider);
    _accountId = active?.id ?? settings?.accounts.firstOrNull?.id;
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final id = _accountId;
    if (id == null || _password.text.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(lockControllerProvider.notifier)
        .unlockWithCredentials(id, _password.text);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = switch (ref.read(lockControllerProvider).failure) {
        LockFailure.credentialsOffline => context.s.lockAccountOffline,
        _ => context.s.lockAccountRejected,
      };
      _password.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final accounts = ref.watch(settingsProvider).valueOrNull?.accounts ?? const [];
    final single = accounts.length == 1;

    return DeckDialog(
      title: s.lockAccountDialogTitle,
      icon: Icons.key,
      width: DeckDialogWidth.md,
      onClose: () => Navigator.of(context).pop(false),
      note: s.lockAccountDialogNote,
      actions: [
        DeckButton(
          label: s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(false),
        ),
        DeckButton(
          label: s.lockUnlock,
          dense: true,
          busy: _busy,
          onTap: _accountId == null ? null : _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (single)
            _staticRow(
              name: (accounts.first.displayName ?? '').isEmpty
                  ? accounts.first.username
                  : accounts.first.displayName!,
              host: Uri.tryParse(accounts.first.baseUrl)?.host ??
                  accounts.first.baseUrl,
            )
          else
            _accountPicker(accounts),
          const SizedBox(height: DeckSpace.lg),
          DeckField(
            controller: _password,
            obscure: true,
            autofocus: true,
            hint: s.lockAccountPasswordHint,
            prefixIcon: Icons.password,
            enabled: !_busy,
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: DeckSpace.md),
            Row(
              children: [
                Icon(Icons.error_outline, size: 13, color: DeckPalette.danger),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    _error!,
                    style: TextStyle(
                      fontSize: DeckType.caption,
                      color: DeckPalette.danger,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),    );
  }

  Widget _staticRow({required String name, required String host}) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: DeckPalette.bg,
        borderRadius: DeckRadius.mdAll,
        border: Border.all(color: DeckPalette.border),
      ),
      child: Row(
        children: [
          Icon(Icons.person_outline, size: 15, color: DeckPalette.faint),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Text(
              '$name · $host',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _accountPicker(List<DeckAccount> accounts) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: DeckPalette.bg,
        borderRadius: DeckRadius.mdAll,
        border: Border.all(color: DeckPalette.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _accountId,
          isExpanded: true,
          isDense: true,
          dropdownColor: DeckPalette.surfaceHi,
          icon: Icon(Icons.expand_more, size: 16, color: DeckPalette.faint),
          style: TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
          items: [
            for (final a in accounts)
              DropdownMenuItem(
                value: a.id,
                child: Text(
                  (a.displayName ?? '').isEmpty
                      ? a.username
                      : a.displayName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _busy
              ? null
              : (id) => setState(() {
                    _accountId = id;
                    _error = null;
                  }),
        ),
      ),
    );
  }
}

/// 设置/修改解锁密码。返回 true 表示已经保存。
Future<bool> showSetLockPasswordDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final done = await showDeckDialog<bool>(
    context: context,
    builder: (context) => const _SetLockPasswordDialog(),
  );
  return done ?? false;
}

class _SetLockPasswordDialog extends ConsumerStatefulWidget {
  const _SetLockPasswordDialog();

  @override
  ConsumerState<_SetLockPasswordDialog> createState() =>
      _SetLockPasswordDialogState();
}

class _SetLockPasswordDialogState
    extends ConsumerState<_SetLockPasswordDialog> {
  final TextEditingController _current = TextEditingController();
  final TextEditingController _next = TextEditingController();
  final TextEditingController _repeat = TextEditingController();
  bool _busy = false;
  String? _error;
  int _strength = 0;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save(DeckSettings settings) async {
    if (_busy) return;
    final next = _next.text;
    setState(() {
      _error = null;
    });
    if (settings.hasLockPassword) {
      final ok = await LockPassword.verify(_current.text, settings.lockPasswordHash!);
      if (!ok) {
        setState(() => _error = context.s.lockPasswordWrongCurrent);
        return;
      }
    }
    if (!LockPassword.isAcceptable(next)) {
      setState(() => _error = context.s.lockPasswordTooShort);
      return;
    }
    if (next != _repeat.text) {
      setState(() => _error = context.s.lockPasswordMismatch);
      return;
    }
    setState(() => _busy = true);
    await ref.read(accountActionsProvider).setLockPassword(next);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final settings = ref.watch(settingsProvider).valueOrNull;
    final changing = settings?.hasLockPassword ?? false;
    final strengthColor = switch (_strength) {
      <= 0 => DeckPalette.danger,
      1 => DeckPalette.warn,
      _ => DeckPalette.ok,
    };

    return DeckDialog(
      title: changing ? s.lockChangePasswordTitle : s.lockSetPasswordTitle,
      subtitle: s.lockSetPasswordSubtitle,
      icon: Icons.lock_outline,
      width: DeckDialogWidth.sm,
      onClose: () => Navigator.of(context).pop(false),
      note: s.lockPasswordForgetHint,
      actions: [
        DeckButton(
          label: s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(false),
        ),
        DeckButton(
          label: s.save,
          dense: true,
          busy: _busy,
          onTap: settings == null ? null : () => _save(settings),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (changing) ...[
            DeckField(
              controller: _current,
              obscure: true,
              autofocus: true,
              hint: s.lockCurrentPassword,
              enabled: !_busy,
            ),
            const SizedBox(height: DeckSpace.lg),
          ],
          DeckField(
            controller: _next,
            obscure: true,
            autofocus: !changing,
            hint: s.lockNewPassword,
            enabled: !_busy,
            onChanged: (value) => setState(
              () => _strength = LockPassword.strength(value),
            ),
          ),
          if (_next.text.isNotEmpty) ...[
            const SizedBox(height: DeckSpace.md),
            Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 4),
                        Expanded(
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(
                              color: i < _strength + 1
                                  ? strengthColor
                                  : DeckPalette.surfaceHi,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: DeckSpace.md),
                Text(
                  s.lockStrength(_strength),
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: strengthColor,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: DeckSpace.lg),
          DeckField(
            controller: _repeat,
            obscure: true,
            hint: s.lockRepeatPassword,
            enabled: !_busy,
            onSubmitted: (_) {
              if (settings != null) _save(settings);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: DeckSpace.md),
            Row(
              children: [
                Icon(Icons.error_outline, size: 13, color: DeckPalette.danger),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    _error!,
                    style: TextStyle(
                      fontSize: DeckType.caption,
                      color: DeckPalette.danger,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),    );
  }
}
