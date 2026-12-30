// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/platform.dart';
import 'package:flutter_nc_deck/src/core/system_shell.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/calendar_settings_group.dart';
import 'package:flutter_nc_deck/src/ui/features/account/log_settings_group.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
              child: DeckPageWidth(
                child: ListView(
                  padding: DeckSpace.panelPage,
                  children: const [
                    NotificationSettingsBody(),
                    CalendarSettingsGroup(),
                    LogSettingsGroup(),
                  ],
                ),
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
    final caps = ref.watch(accountCapabilitiesProvider);

    Future<void> guard(Future<bool> Function() run) async {
      final ok = await run();
      if (ok || !context.mounted) return;
      context.toastError(context.s.remindersDenied);
    }

    // 全是一件事（「通知怎么来、怎么显示」）的选项，所以并成一组：
    // 分成「系统通知 / 应用内未读 / 图标角标」三组时，三个组名都是绕着
    // 「通知」转的同义词，扫一眼分不清该去哪一组找。
    return DeckGroup(
      label: context.s.notifications,
      hint: context.s.settingsGroupNotifications,
      top: 18,
      children: [
        if (supportsLocalReminders)
          _SwitchRow(
            icon: Icons.notifications_active_outlined,
            label: context.s.remindersEnabled,
            hint: context.s.remindersHint,
            value: settings?.dueReminders ?? true,
            onChanged: (v) => guard(() => actions.setDueReminders(v)),
          )
        else
          DeckRow(
            icon: Icons.notifications_active_outlined,
            title: context.s.remindersEnabled,
            hint: context.s.remindersUnsupported,
          ),
        // 服务器推送/轮询通知只对已连接账号有意义；本地空间只有到期提醒。
        if (caps.notifications)
          _SwitchRow(
            icon: Icons.cloud_sync_outlined,
            label: context.s.serverNotificationsEnabled,
            hint: context.s.serverNotificationsHint,
            value: settings?.serverNotifications ?? true,
            onChanged: (v) => guard(() => actions.setServerNotifications(v)),
          ),
        if (SystemShell.instance.supportsNotificationSettings)
          DeckRow(
            icon: Icons.settings_suggest_outlined,
            title: context.s.openSystemSettings,
            hint: context.s.notificationsPermissionHint,
            chevron: true,
            onTap: () async {
              final ok = await SystemShell.instance.openNotificationSettings();
              if (ok || !context.mounted) return;
              context.toastError(context.s.systemSettingsFailed);
            },
          ),
        DeckRow(
          icon: Icons.fiber_manual_record_outlined,
          title: context.s.inAppBadgesSection,
          hint: context.s.inAppBadgesHint,
          trailing: _BadgeStylePicker(
            value: settings?.badgeStyle ?? DeckBadgeStyle.number,
            onChanged: (style) => actions.setBadgeStyle(style),
          ),
        ),
        if (SystemShell.instance.supportsAppIconBadge)
          _SwitchRow(
            icon: Icons.apps,
            label: context.s.appIconBadgeLabel,
            hint: context.s.appIconBadgeHint,
            value: settings?.appIconBadge ?? true,
            onChanged: (v) => actions.setAppIconBadge(v),
          )
        else
          DeckRow(
            icon: Icons.apps,
            title: context.s.appIconBadgeLabel,
            hint: context.s.appIconBadgeUnsupported,
          ),
      ],
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.label,
    required this.hint,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return DeckRow(
      icon: icon,
      title: label,
      hint: hint,
      trailing: Switch.adaptive(value: value, onChanged: onChanged),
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

  @override
  Widget build(BuildContext context) {
    return DeckSegmented<DeckBadgeStyle>(
      values: DeckBadgeStyle.values,
      value: value,
      labelOf: _label,
      onChanged: onChanged,
      size: DeckSegSize.mini,
    );
  }

}
