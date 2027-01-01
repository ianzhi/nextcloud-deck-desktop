// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io' show Platform;

import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/core/biometric.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/feedback.dart';
import 'package:flutter_nc_deck/src/core/platform.dart';
import 'package:flutter_nc_deck/src/core/third_party.dart';
import 'package:flutter_nc_deck/src/core/user_profile.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/updater_state.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/calendar_settings_group.dart';
import 'package:flutter_nc_deck/src/ui/features/account/avatar_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/donate_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/local_space_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/user_status_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/log_settings_group.dart';
import 'package:flutter_nc_deck/src/ui/features/account/search_index_settings_group.dart';
import 'package:flutter_nc_deck/src/ui/features/lock/lock_dialogs.dart';
import 'package:flutter_nc_deck/src/ui/features/pomodoro/pomo_settings_view.dart';
import 'package:flutter_nc_deck/src/ui/pages/feedback_page.dart';
import 'package:flutter_nc_deck/src/ui/pages/notifications_settings_page.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/avatar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

part 'parts/settings/account_section.dart';
part 'parts/settings/settings_pickers.dart';
part 'parts/settings/security_section.dart';
part 'parts/settings/update_section.dart';

/// 设置页：外观 / 语言 / 通知 / 同步 / 反馈 / 关于，一页到底。
///
/// 账号不在这里——账号的增删切换是「我的」页的事（一个账号也可能连多台服务器），
/// 设置页再放一份同样的列表，等于把同一个动作摆两处、状态还得两边同步。
class SettingsView extends ConsumerWidget {
  const SettingsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);
    ref.watch(panelViewProvider);
    final settings = settingsAsync.valueOrNull;
    // 手机上左右各留 16 就够；桌面上按项目规范用 DeckSpace.page。
    final compact = isCompactWidth(context);
    final active = settings?.active;
    final caps = ref.watch(accountCapabilitiesProvider);
    final meta = active?.isLocal == true
        ? [active!.label, 'v$appVersion'].join(' · ')
        : [
            if (active != null) active.host,
            if (active != null) active.username,
            'v$appVersion',
          ].join(' · ');

    // 一页九组，全量构建要 150ms 以上——第一屏其实只看得见页头和前一两组。
    // 改成 ListView 分项挂载：滚到哪儿建哪儿，没进视口的分组连 provider 都
    // 还没被 watch（日志统计那种「首帧后立刻扫盘」的开销就跟着推后了）。
    // 分组内容、顺序、间距都不变，变的只是构建时机。
    final sections = <Widget>[
      // 文档型页面（设置、许可协议这些）用 20 号页标题 + 同行灰字说明，
      // 和看板/列表页那条 56 高的横带区分开：层级不同，规格才不同。
      DeckPaneHeader(
        title: context.s.settings,
        subtitle: meta,
        padding: const EdgeInsets.only(bottom: DeckSpace.lg),
      ),

      const AccountSettingsGroup(),

      DeckGroup(
        label: context.s.themeSection,
        hint: context.s.settingsGroupAppearance,
        top: 18,
        children: [
          _PickRow<DeckThemeMode>(
            icon: Icons.dark_mode_outlined,
            title: context.s.settingsRowTheme,
            value: settings?.themeMode ?? DeckThemeMode.system,
            options: DeckThemeMode.values,
            labelOf: (context, mode) => switch (mode) {
              DeckThemeMode.system => context.s.themeSystem,
              DeckThemeMode.light => context.s.themeLight,
              DeckThemeMode.dark => context.s.themeDark,
            },
            onChanged: (mode) =>
                ref.read(accountActionsProvider).setThemeMode(mode),
          ),
          DeckRow(
            icon: Icons.palette_outlined,
            title: context.s.accentSection,
            trailing: _Swatches(
              value: settings?.accent ?? DeckAccent.blue,
              onChanged: (accent) =>
                  ref.read(accountActionsProvider).setAccent(accent),
            ),
          ),
          DeckRow(
            icon: Icons.view_agenda_outlined,
            title: context.s.contentWidthSection,
            hint: context.s.settingsContentWidthRowHint,
            trailing: DeckSegmented<DeckContentWidth>(
              values: DeckContentWidth.values,
              value: settings?.contentWidth ?? DeckContentWidth.fixed,
              labelOf: (context, width) => switch (width) {
                DeckContentWidth.fixed => context.s.contentWidthFixed,
                DeckContentWidth.full => context.s.contentWidthFull,
              },
              onChanged: (width) =>
                  ref.read(accountActionsProvider).setContentWidth(width),
            ),
          ),
          _PickRow<DeckTextSize>(
            icon: Icons.format_size,
            title: context.s.textSizeSection,
            // 桌面端没有系统字号，不列「跟随系统」；存量配置里存的是
            // system 时按标准显示，选一遍就落成标准。
            value: (settings?.textSize ?? DeckTextSize.system)
                .resolved(systemScalesText: isMobilePlatform),
            options: [
              for (final size in DeckTextSize.values)
                if (isMobilePlatform || size != DeckTextSize.system) size,
            ],
            labelOf: (context, size) => switch (size) {
              DeckTextSize.system => context.s.textSizeSystem,
              DeckTextSize.small => context.s.textSizeSmall,
              DeckTextSize.standard => context.s.textSizeStandard,
              DeckTextSize.large => context.s.textSizeLarge,
              DeckTextSize.xlarge => context.s.textSizeXLarge,
            },
            onChanged: (size) =>
                ref.read(accountActionsProvider).setTextSize(size),
          ),
        ],
      ),

      DeckGroup(
        label: context.s.languageSection,
        hint: context.s.settingsGroupLanguage,
        children: [
          _PickRow<DeckLanguage>(
            icon: Icons.translate,
            title: context.s.settingsRowLanguage,
            value: settings?.language ?? DeckLanguage.system,
            options: DeckLanguage.values,
            labelOf: (context, language) => switch (language) {
              DeckLanguage.system => context.s.languageSystem,
              DeckLanguage.en => context.s.languageEnglish,
              DeckLanguage.zh => context.s.languageChinese,
            },
            onChanged: (language) =>
                ref.read(accountActionsProvider).setLanguage(language),
          ),
        ],
      ),

      const SecuritySettingsGroup(),

      // 通知组里到期提醒/角标是本机能力，始终保留；仅「服务器通知」
      // 开关在 NotificationSettingsBody 内按能力位隐藏。
      const NotificationSettingsBody(),

      const PomoSettingsEntryGroup(),

      // 日历组在组件内部按能力位隐藏（手机通知设置页也复用它）。
      const CalendarSettingsGroup(),

      const SearchIndexSettingsGroup(),

      const LogSettingsGroup(),

      // 手动同步/待发送队列只对服务器账号有意义。
      if (caps.remoteWrites) const _SyncSection(),

      DeckGroup(
        label: context.s.feedbackSection,
        hint: context.s.settingsGroupFeedback,
        children: [
          DeckRow(
            icon: Icons.bug_report_outlined,
            title: context.s.feedbackSubmit,
            hint: context.s.feedbackIntro,
            trailing:
                Icon(Icons.open_in_new, size: 14, color: DeckPalette.faint),
            onTap: () => showFeedback(context),
          ),
          DeckRow(
            icon: Icons.forum_outlined,
            title: context.s.feedbackExisting,
            chevron: true,
            onTap: () => launchUrl(feedbackIssuesUri(),
                mode: LaunchMode.externalApplication),
          ),
        ],
      ),

      DeckGroup(
        label: context.s.aboutSection,
        hint: '$appName $appVersion',
        children: [
          DeckRow(
            icon: Icons.article_outlined,
            title: context.s.licenseLabel,
            chevron: true,
            onTap: () =>
                ref.read(panelViewProvider.notifier).state = PanelView.licenses,
          ),
          DeckRow(
            icon: Icons.extension_outlined,
            title: context.s.thirdPartyLabel,
            hint: context.s.thirdPartyCount(thirdPartyPackages.length),
            chevron: true,
            onTap: () => ref.read(panelViewProvider.notifier).state =
                PanelView.thirdParty,
          ),
          DeckRow(
            icon: Icons.coffee_outlined,
            title: context.s.donateSection,
            hint: context.s.donateDetail,
            chevron: true,
            onTap: () => showDonateDialog(context),
          ),
        ],
      ),

      if (supportsSelfUpdate) const UpdateSection(),
      const SizedBox(height: 30),
    ];

    final padding =
        compact ? const EdgeInsets.fromLTRB(16, 18, 16, 30) : DeckSpace.page;
    // 设置页跟「内容宽度」走：定宽居中、全宽拉满，和列表页同一口径。
    // 宽度夹在每一项上（而不是套整个列表），才能保持懒挂载。
    final result = ListView.builder(
      padding: padding,
      itemCount: sections.length,
      itemBuilder: (context, index) => DeckPageWidth(child: sections[index]),
    );
    return result;
  }
}

/// 账号列表里的一行：头像、显示名、用户@服务器、当前标记 / 切换、删除。
///
/// 外层已经是分组卡片，这里不再自己画一层 surface——两层描边叠起来像贴错图。
class AccountRow extends StatelessWidget {
  const AccountRow({
    super.key,
    required this.account,
    required this.active,
    required this.onSwitch,
    required this.onRemove,
  });

  final DeckAccount account;
  final bool active;
  final VoidCallback onSwitch;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: active
          ? DeckPalette.accent.withValues(alpha: 0.07)
          : Colors.transparent,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          AccountOrSpaceAvatar(account: account, size: 28),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  account.label,
                  style: TextStyle(
                    fontSize: DeckType.label,
                    fontWeight: FontWeight.w500,
                    color: DeckPalette.text,
                  ),
                ),
                Text(
                  account.isLocal
                      ? context.s.localBadge
                      : '${account.username} @ ${account.host}',
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: DeckPalette.faint,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: DeckSpace.sm),
          if (active)
            DeckTag(label: context.s.currentTag)
          else
            DeckButton(
              label: context.s.switchAccount,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: onSwitch,
            ),
          IconBtn(
            icon: Icons.delete_outline,
            tooltip: context.s.removeAccount,
            onTap: onRemove,
          ),
        ],
      ),
    );
  }
}
