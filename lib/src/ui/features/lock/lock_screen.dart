// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/biometric.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/platform.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/lock_controller.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/features/lock/lock_dialogs.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';

/// 锁屏闸门：没锁就是原样返回，锁了就换成整窗遮罩。
///
/// 两条硬规矩：
/// 1. 遮罩是**不透明**的（不是半透、不是毛玻璃）。看板名和卡片标题只要透出一
///    点，锁屏就等于没锁。
/// 2. 背后的界面在锁着时不接受指针、不持有焦点、也不接受键盘：不是「盖一层
///    让用户点不到」，而是把输入这条路整个断掉。
class LockGate extends ConsumerWidget {
  const LockGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked = ref.watch(lockedProvider);
    if (!locked) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        // 藏起来的界面仍留在树里（滚动位置、正在编辑的卡片都还在），
        // 但不布局、不绘制、不响应输入，解锁后接着用。
        Offstage(
          offstage: true,
          child: TickerMode(
            enabled: false,
            child: ExcludeFocus(
              excluding: true,
              child: IgnorePointer(ignoring: true, child: child),
            ),
          ),
        ),
        const LockScreen(),
      ],
    );
  }
}

/// 锁屏界面本体。
///
/// 设计稿 F1/F2/F7：420 宽的解锁卡居中（移动端满宽），从上到下是图标、标题、
/// 「谁 · 哪台服务器」、一句为什么锁上、密码框、解锁按钮、生物认证、账号强解锁。
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final TextEditingController _password = TextEditingController();
  final FocusNode _passwordFocus = FocusNode();

  /// 冷却倒计时：只在冷却期间跑，平时不占帧（否则测试里永远不静止）。
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // 系统认证能唤起就自动唤起一次：这是锁屏最顺手的入口。
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoBiometric());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _autoBiometric() async {
    if (!mounted) return;
    final service = ref.read(biometricProvider);
    final settings = ref.read(settingsProvider).valueOrNull;
    if (settings == null || !settings.lockBiometric || !service.available) {
      return;
    }
    await ref.read(lockControllerProvider.notifier).unlockWithBiometric();
  }

  void _syncTicker({required bool need}) {
    if (need && _ticker == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {});
        final cooling = ref.read(lockControllerProvider).cooling;
        if (!cooling) {
          _ticker?.cancel();
          _ticker = null;
        }
      });
    } else if (!need && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }
  }

  Future<void> _submit() async {
    final text = _password.text;
    if (text.isEmpty) return;
    final ok = await ref
        .read(lockControllerProvider.notifier)
        .unlockWithPassword(text);
    if (!ok && mounted) {
      _password.clear();
      _passwordFocus.requestFocus();
    }
  }

  Future<void> _unlockWithAccount() async {
    final done = await showLockAccountDialog(context, ref);
    if (done && mounted) {
      // 强解锁成功后，顺手提示一下要不要重设锁屏密码——忘了密码的人
      // 大概率就是从这个入口进来的，别让他再去设置页找。
      if (!mounted) return;
      await _offerResetPassword();
    }
  }

  Future<void> _offerResetPassword() async {
    final yes = await confirm(
      context,
      title: context.s.lockChangePasswordTitle,
      detail: context.s.lockSetPasswordSubtitle,
      confirmLabel: context.s.lockPasswordRow,
    );
    if (!yes || !mounted) return;
    await showSetLockPasswordDialog(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final state = ref.watch(lockControllerProvider);
    final settings = ref.watch(settingsProvider).valueOrNull;
    final account = ref.watch(activeAccountProvider);
    final service = ref.watch(biometricProvider);

    final narrow = MediaQuery.sizeOf(context).width < kCompactBreakpoint;
    final coolingLeft = state.cooldownSeconds(DateTime.now());
    _syncTicker(need: state.cooling);

    final showBio = BiometricService.platformSupports &&
        (settings?.lockBiometric ?? false) &&
        service.available;

    return ColoredBox(
      color: DeckPalette.bg,
      child: Focus(
        autofocus: true,
        // 兜底：锁屏层是 primary focus，凡是没有被密码框吃掉的按键
        // （Esc、Tab、⌘K、⌘N、方向键……）一律在这里终止，不再往下传。
        onKeyEvent: (node, event) => KeyEventResult.handled,
        child: Shortcuts(
          // Tab / Esc 也不再交给框架的焦点遍历与返回键处理。
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.tab): DoNothingAndStopPropagationIntent(),
            SingleActivator(LogicalKeyboardKey.escape):
                DoNothingAndStopPropagationIntent(),
          },
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: narrow ? 24 : 40,
                vertical: 32,
              ),
              child: SizedBox(
                width: narrow ? double.infinity : 420,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _badge(state, s),
                    const SizedBox(height: DeckSpace.xxl),
                    Text(
                      s.lockTitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: DeckType.headline,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                        color: DeckPalette.text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _who(account),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: DeckType.body,
                        color: DeckPalette.sub,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _why(state, settings, s),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: DeckType.caption,
                        color: DeckPalette.faint,
                      ),
                    ),
                    const SizedBox(height: 22),
                    _passwordField(state, narrow, s),
                    if (_errorText(state, s) case final error?)
                      Padding(
                        padding: const EdgeInsets.only(top: DeckSpace.md),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              state.failure == LockFailure.coolingDown
                                  ? Icons.schedule
                                  : Icons.error_outline,
                              size: 13,
                              color: state.failure == LockFailure.coolingDown
                                  ? DeckPalette.warn
                                  : DeckPalette.danger,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                error,
                                style: TextStyle(
                                  fontSize: DeckType.caption,
                                  color: state.failure == LockFailure.coolingDown
                                      ? DeckPalette.warn
                                      : DeckPalette.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: DeckSpace.lg),
                    _unlockButton(state, coolingLeft, narrow, s),
                    if (showBio) ...[
                      const SizedBox(height: DeckSpace.lg),
                      _bioButton(service, narrow, s),
                    ],
                    const SizedBox(height: 14),
                    _forgotLine(narrow, s),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _badge(LockStatus state, DeckStrings s) {
    final tone = state.failure == LockFailure.coolingDown
        ? DeckPalette.faint
        : (state.failure != null ? DeckPalette.danger : DeckPalette.accent);
    return Center(
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: DeckPalette.surfaceHi,
          borderRadius: BorderRadius.circular(DeckRadius.xl - 8),
          border: Border.all(color: DeckPalette.border),
        ),
        child: Icon(
          state.failure == null ? Icons.lock_outline : Icons.lock_clock,
          size: 22,
          color: tone,
        ),
      ),
    );
  }

  String _who(DeckAccount? account) {
    if (account == null) return '';
    final name = (account.displayName ?? '').isEmpty
        ? account.username
        : account.displayName!;
    final host = Uri.tryParse(account.baseUrl)?.host ?? account.baseUrl;
    return '$name · $host';
  }

  String _why(LockStatus state, DeckSettings? settings, DeckStrings s) {
    switch (state.reason) {
      case LockReason.startup:
        return s.lockWhyStartup;
      case LockReason.idle:
        final minutes = settings?.lockIdle.minutes ?? 0;
        return minutes > 0 ? s.lockWhyIdle(minutes) : s.lockWhyManual;
      case LockReason.manual:
        return s.lockWhyManual;
      case LockReason.accountChanged:
        return s.lockWhyAccountChanged;
    }
  }

  String? _errorText(LockStatus state, DeckStrings s) {
    switch (state.failure) {
      case null:
        return null;
      case LockFailure.wrongPassword:
        return s.lockWrongPassword(state.remainingAttempts);
      case LockFailure.coolingDown:
        final left = state.cooldownSeconds(DateTime.now());
        return left > 0 ? s.lockCoolingDown(left) : s.lockTooManyAttempts;
      case LockFailure.credentialRejected:
        return s.lockAccountRejected;
      case LockFailure.credentialsOffline:
        return s.lockAccountOffline;
      case LockFailure.noPassword:
        return s.lockNoPasswordSet;
    }
  }

  Widget _passwordField(LockStatus state, bool narrow, DeckStrings s) {
    final error = state.failure != null &&
        state.failure != LockFailure.coolingDown;
    return SizedBox(
      height: narrow ? 46 : 40,
      child: TextField(
        controller: _password,
        focusNode: _passwordFocus,
        obscureText: true,
        enabled: !state.busy,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14,
          letterSpacing: 3,
          color: DeckPalette.text,
        ),
        decoration: InputDecoration(
          hintText: s.lockPasswordHint,
          hintStyle: TextStyle(
            fontSize: DeckType.body,
            letterSpacing: 0,
            color: DeckPalette.faint,
          ),
          filled: true,
          fillColor: error
              ? DeckPalette.danger.withValues(alpha: 0.08)
              : DeckPalette.surface,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          border: _fieldBorder(DeckPalette.border),
          enabledBorder: _fieldBorder(
            error ? DeckPalette.danger.withValues(alpha: 0.55) : DeckPalette.border,
          ),
          focusedBorder: _fieldBorder(
            error
                ? DeckPalette.danger.withValues(alpha: 0.75)
                : DeckPalette.accent.withValues(alpha: 0.7),
          ),
          disabledBorder: _fieldBorder(DeckPalette.border),
        ),
        onSubmitted: (_) => _submit(),
      ),
    );
  }

  OutlineInputBorder _fieldBorder(Color color) => OutlineInputBorder(
        borderRadius: DeckRadius.mdAll,
        borderSide: BorderSide(color: color),
      );

  Widget _unlockButton(
    LockStatus state,
    int coolingLeft,
    bool narrow,
    DeckStrings s,
  ) {
    final disabled = state.busy || coolingLeft > 0;
    final label = coolingLeft > 0
        ? s.lockUnlockIn(coolingLeft)
        : s.lockUnlock;
    return DeckButton(
      label: label,
      expand: true,
      busy: state.busy,
      onTap: disabled ? null : _submit,
    );
  }

  Widget _bioButton(BiometricService service, bool narrow, DeckStrings s) {
    final label = switch (true) {
      _ when Platform.isMacOS || Platform.isIOS => s.lockBiometricTouchId,
      _ when Platform.isWindows => s.lockBiometricHello,
      _ when isMobilePlatform => s.lockBiometricFingerprint,
      _ => s.lockBiometricDefault,
    };
    return SizedBox(
      height: narrow ? 44 : 34,
      child: Center(
        child: TextButton.icon(
          onPressed: () => ref
              .read(lockControllerProvider.notifier)
              .unlockWithBiometric(),
          icon: Icon(Icons.fingerprint, size: 16, color: DeckPalette.accent),
          label: Text(
            label,
            style: TextStyle(
              fontSize: DeckType.body,
              color: DeckPalette.text,
            ),
          ),
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: RoundedRectangleBorder(
              borderRadius: DeckRadius.mdAll,
              side: BorderSide(color: DeckPalette.border),
            ),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
    );
  }

  Widget _forgotLine(bool narrow, DeckStrings s) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          s.lockForgot,
          style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
        ),
        const SizedBox(width: 4),
        TextButton(
          onPressed: _unlockWithAccount,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            s.lockUseAccountPassword,
            style: TextStyle(
              fontSize: DeckType.caption,
              fontWeight: FontWeight.w600,
              color: DeckPalette.sub,
              decoration: TextDecoration.underline,
              decorationColor: DeckPalette.border,
            ),
          ),
        ),
      ],
    );
  }
}
