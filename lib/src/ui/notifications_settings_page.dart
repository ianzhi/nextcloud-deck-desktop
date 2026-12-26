// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../core/platform.dart';
import '../core/system_shell.dart';
import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'design/components.dart';
import 'mobile_title_bar.dart';
import 'theme.dart';

/// 通知设置页：提醒、未读提示、图标角标三件事集中在一处。
///
/// 之前「到期提醒」「服务器通知」两个开关散在「我的 → 外观」和桌面设置页里，
/// 用户找「通知怎么关」得先想到外观——所以收拢成一页，系统通知的权限入口
/// 也放在这里，权限被拒时能直接跳到系统设置。
class NotificationSettingsPage extends StatelessWidget {
  const NotificationSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MobileTitleBar(
            title: context.s.notificationSettings,
            leading: TitleBarAction(
              icon: Icons.arrow_back,
              tooltip: context.s.close,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: const [NotificationSettingsBody()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 设置内容本体。桌面设置页也直接嵌这一块，避免两处各写一套。
class NotificationSettingsBody extends ConsumerWidget {
  const NotificationSettingsBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final actions = ref.read(accountActionsProvider);

    Future<void> guard(Future<bool> Function() run) async {
      final ok = await run();
      if (ok || !context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(context.s.remindersDenied)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.s.notificationSettingsHint,
          style: TextStyle(
            fontSize: DeckType.caption,
            color: DeckPalette.faint,
            height: 1.55,
          ),
        ),
        const SizedBox(height: 22),
        DeckSection(
          title: context.s.systemNotificationsSection,
          children: [
            if (supportsLocalReminders) ...[
              _SwitchRow(
                label: context.s.remindersEnabled,
                hint: context.s.remindersHint,
                value: settings?.dueReminders ?? true,
                onChanged: (v) => guard(() => actions.setDueReminders(v)),
              ),
              const SizedBox(height: 18),
            ] else ...[
              // Windows 上排不了本地通知：不给假开关，直接说明白。
              Text(
                context.s.remindersUnsupported,
                style: TextStyle(
                  fontSize: DeckType.caption,
                  color: DeckPalette.faint,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 18),
            ],
            _SwitchRow(
              label: context.s.serverNotificationsEnabled,
              hint: context.s.serverNotificationsHint,
              value: settings?.serverNotifications ?? true,
              onChanged: (v) => guard(() => actions.setServerNotifications(v)),
            ),
            if (SystemShell.instance.supportsNotificationSettings) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.s.notificationsPermissionHint,
                      style: TextStyle(
                        fontSize: DeckType.caption,
                        color: DeckPalette.faint,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  DeckButton(
                    label: context.s.openSystemSettings,
                    icon: Icons.settings_suggest_outlined,
                    kind: DeckButtonKind.ghost,
                    dense: true,
                    onTap: () async {
                      final ok = await SystemShell.instance
                          .openNotificationSettings();
                      if (ok || !context.mounted) return;
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(content: Text(context.s.systemSettingsFailed)),
                      );
                    },
                  ),
                ],
              ),
            ],
          ],
        ),
        const SizedBox(height: 26),
        DeckSection(
          title: context.s.inAppBadgesSection,
          description: context.s.inAppBadgesHint,
          gap: 12,
          children: [
            _BadgeStylePicker(
              value: settings?.badgeStyle ?? DeckBadgeStyle.number,
              onChanged: (style) => actions.setBadgeStyle(style),
            ),
          ],
        ),
        const SizedBox(height: 26),
        DeckSection(
          title: context.s.appIconBadgeLabel,
          children: [
            if (SystemShell.instance.supportsAppIconBadge)
              _SwitchRow(
                label: context.s.appIconBadgeLabel,
                hint: context.s.appIconBadgeHint,
                value: settings?.appIconBadge ?? true,
                onChanged: (v) => actions.setAppIconBadge(v),
              )
            else
              Text(
                context.s.appIconBadgeUnsupported,
                style: TextStyle(
                  fontSize: DeckType.caption,
                  color: DeckPalette.faint,
                  height: 1.55,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style:
                    TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
              ),
            ),
            Switch.adaptive(value: value, onChanged: onChanged),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          hint,
          style: TextStyle(
            fontSize: DeckType.caption,
            color: DeckPalette.faint,
            height: 1.55,
          ),
        ),
      ],
    );
  }
}

/// 数字 / 红点 / 不提示，三选一。
class _BadgeStylePicker extends StatelessWidget {
  const _BadgeStylePicker({required this.value, required this.onChanged});

  final DeckBadgeStyle value;
  final ValueChanged<DeckBadgeStyle> onChanged;

  String _label(BuildContext context, DeckBadgeStyle style) => switch (style) {
        DeckBadgeStyle.number => context.s.badgeStyleNumber,
        DeckBadgeStyle.dot => context.s.badgeStyleDot,
        DeckBadgeStyle.none => context.s.badgeStyleNone,
      };

  IconData _icon(DeckBadgeStyle style) => switch (style) {
        DeckBadgeStyle.number => Icons.filter_9_plus_outlined,
        DeckBadgeStyle.dot => Icons.fiber_manual_record,
        DeckBadgeStyle.none => Icons.notifications_off_outlined,
      };

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          for (final style in DeckBadgeStyle.values)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Semantics(
                  selected: style == value,
                  button: true,
                  label: _label(context, style),
                  child: Material(
                    color: style == value
                        ? DeckPalette.accent.withValues(alpha: 0.14)
                        : Colors.transparent,
                    borderRadius: DeckRadius.smAll,
                    child: InkWell(
                      mouseCursor: DeckCursor.click,
                      borderRadius: DeckRadius.smAll,
                      onTap: () => onChanged(style),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _icon(style),
                              size: 15,
                              color: style == value
                                  ? DeckPalette.accent
                                  : DeckPalette.sub,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _label(context, style),
                              style: TextStyle(
                                fontSize: DeckType.body,
                                fontWeight: style == value
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: style == value
                                    ? DeckPalette.accent
                                    : DeckPalette.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
