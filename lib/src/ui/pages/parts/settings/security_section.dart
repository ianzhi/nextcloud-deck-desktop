// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../../settings_view.dart';

/// 设置页「安全」组：锁屏总开关、解锁密码、生物认证、自动锁屏、立即锁定。
///
/// 设计稿 F3 的位置是「外观 → 安全 → 语言」，比把这几项塞进「关于」或者单独
/// 开一页都更符合直觉：这是每天会顺手改一次的东西，不该藏在二级页里。
class SecuritySettingsGroup extends ConsumerStatefulWidget {
  const SecuritySettingsGroup({super.key});

  @override
  ConsumerState<SecuritySettingsGroup> createState() =>
      _SecuritySettingsGroupState();
}

class _SecuritySettingsGroupState
    extends ConsumerState<SecuritySettingsGroup> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // 生物认证能力是异步问系统的；设置页一打开就问一次，用户刚在系统里
    // 录了指纹也能立刻反映出来。
    ref.read(biometricProvider).probe();
  }

  Future<void> _toggleLock(bool enabled) async {
    if (_busy) return;
    final settings = ref.read(settingsProvider).valueOrNull;
    if (settings == null) return;
    if (enabled && !settings.hasLockPassword) {
      // 没密码就锁 = 把用户自己关在门外。先让他设一个，设完再打开开关。
      final saved = await showSetLockPasswordDialog(context, ref);
      if (!saved || !mounted) return;
    }
    setState(() => _busy = true);
    await ref.read(accountActionsProvider).setLockEnabled(enabled);
    if (!mounted) return;
    setState(() => _busy = false);
    await ref.read(lockControllerProvider.notifier).settingsChanged();
  }

  Future<void> _toggleBiometric(bool enabled) async {
    if (enabled) {
      final service = ref.read(biometricProvider);
      if (!service.available) await service.probe();
      if (!service.available) return;
    }
    await ref.read(accountActionsProvider).setLockBiometric(enabled);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final settings = ref.watch(settingsProvider).valueOrNull;
    final enabled = settings?.lockEnabled ?? false;
    final hasPassword = settings?.hasLockPassword ?? false;
    final biometricOn = settings?.lockBiometric ?? false;
    final service = ref.watch(biometricProvider);
    final idle = settings?.lockIdle ?? DeckAutoLock.min5;

    final showBiometric = BiometricService.platformSupports;

    return DeckGroup(
      label: s.securitySection,
      hint: s.securitySectionHint,
      children: [
        DeckRow(
          icon: Icons.lock_outline,
          title: s.lockRowTitle,
          hint: s.lockRowHint,
          trailing: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Switch.adaptive(value: enabled, onChanged: _toggleLock),
        ),
        DeckRow(
          icon: Icons.password,
          title: s.lockPasswordRow,
          hint: hasPassword ? null : s.lockNeedPasswordFirst,
          chevron: true,
          trailing: Text(
            hasPassword ? s.lockPasswordSet : s.lockPasswordNotSet,
            style: TextStyle(
              fontSize: DeckType.caption,
              color: hasPassword ? DeckPalette.sub : DeckPalette.faint,
            ),
          ),
          onTap: () => showSetLockPasswordDialog(context, ref),
        ),
        if (showBiometric)
          DeckRow(
            icon: Icons.fingerprint,
            title: s.lockBiometricRow,
            hint: service.available
                ? (Platform.isMacOS || Platform.isIOS
                    ? s.lockBiometricRowHintTouch
                    : s.lockBiometricRowHintGeneric)
                : s.lockBiometricUnavailable,
            trailing: Switch.adaptive(
              value: biometricOn && service.available,
              onChanged: service.available ? _toggleBiometric : null,
            ),
          ),
        if (enabled)
          _PickRow<DeckAutoLock>(
            icon: Icons.timer_outlined,
            title: s.lockAutoLockRow,
            value: idle,
            options: DeckAutoLock.values,
            labelOf: (context, value) => value.minutes == 0
                ? context.s.lockNever
                : context.s.lockMinutes(value.minutes),
            onChanged: (value) =>
                ref.read(accountActionsProvider).setLockIdle(value),
          )
        else
          DeckRow(
            icon: Icons.timer_outlined,
            title: s.lockAutoLockRow,
            trailing: Text(
              idle.minutes == 0 ? s.lockNever : s.lockMinutes(idle.minutes),
              style: TextStyle(
                fontSize: DeckType.caption,
                color: DeckPalette.faint,
              ),
            ),
          ),
        DeckRow(
          icon: Icons.lock_person_outlined,
          title: s.lockNow,
          trailing: DeckButton(
            label: s.lockNow,
            kind: DeckButtonKind.secondary,
            dense: true,
            onTap: enabled
                ? () => ref.read(lockControllerProvider.notifier).lockNow()
                : null,
          ),
        ),
      ],
    );
  }
}
