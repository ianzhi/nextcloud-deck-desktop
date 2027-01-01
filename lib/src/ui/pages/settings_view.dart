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

/// 名称后的小标签色调：本机=中性灰，待重连=琥珀。
enum _AccountTagTone { neutral, warning }

class _AccountMiniTag extends StatelessWidget {
  const _AccountMiniTag({required this.text, required this.tone});

  final String text;
  final _AccountTagTone tone;

  @override
  Widget build(BuildContext context) {
    final warning = tone == _AccountTagTone.warning;
    final color = warning ? DeckPalette.warn : DeckPalette.sub;
    return Container(
      height: 19,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: warning
            ? DeckPalette.warn.withValues(alpha: 0.13)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: warning
              ? DeckPalette.warn.withValues(alpha: 0.28)
              : DeckPalette.border,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          height: 1,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: color,
        ),
      ),
    );
  }
}

/// 账号列表里的一行：头像、名称 + 类型标签、副标题、切换/重登与 ⋯ 菜单。
///
/// 服务器账号与本机空间混排，不再分组；类型只靠名称后的小标签和副标题区分。
/// 外层已经是分组卡片，这里不再自己画一层 surface——两层描边叠起来像贴错图。
class AccountRow extends StatelessWidget {
  const AccountRow({
    super.key,
    required this.account,
    required this.active,
    required this.onSwitch,
    required this.onRemove,
    this.onDetach,
    this.onRelogin,
    this.onSync,
    this.pendingCount,
  });

  final DeckAccount account;
  final bool active;
  final VoidCallback onSwitch;
  final VoidCallback onRemove;

  /// 在线服务器账号「退出并保留本机数据」。
  final VoidCallback? onDetach;

  /// 退出保留账号的「重新登录」。
  final VoidCallback? onRelogin;

  /// 当前账号的「立即同步」。
  final VoidCallback? onSync;

  /// 该账号待发送队列条数；仅当前账号由同步状态实时给出，其余为 null。
  final int? pendingCount;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final local = account.isLocal;
    final detached = account.isOfflineCopy;

    final String subtitle;
    final Color subtitleColor;
    if (local) {
      subtitle = s.localBadge;
      subtitleColor = DeckPalette.faint;
    } else if (detached) {
      final pending = pendingCount ?? 0;
      subtitle = pending > 0
          ? s.accountPendingChanges(pending)
          : s.accountKeptOfflineHint;
      subtitleColor = pending > 0 ? DeckPalette.warn : DeckPalette.faint;
    } else {
      subtitle = '${account.username} @ ${account.host}';
      subtitleColor = DeckPalette.faint;
    }

    final compact = isCompactWidth(context);
    final actions = _buildActions(context);

    final row = Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      child: Row(
        children: [
          AccountOrSpaceAvatar(account: account, size: 32),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        account.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: DeckType.label,
                          fontWeight: FontWeight.w600,
                          color: DeckPalette.text,
                        ),
                      ),
                    ),
                    if (local) ...[
                      const SizedBox(width: 8),
                      _AccountMiniTag(
                        text: s.accountLocalTag,
                        tone: _AccountTagTone.neutral,
                      ),
                    ] else if (detached) ...[
                      const SizedBox(width: 8),
                      _AccountMiniTag(
                        text: s.accountReconnectTag,
                        tone: _AccountTagTone.warning,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: subtitleColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: DeckSpace.sm),
          if (compact) ...[
            // 窄屏（设计帧 5）：列表行保持干净，当前态给一枚标签，
            // 其余操作收进底部操作表；整行点击即切换，长按也能呼出。
            if (active && !detached) DeckTag(label: s.currentTag),
            _ManageButton(
              onTap: () => _showAccountSheet(context, actions),
            ),
          ] else ...[
            // 宽屏（设计帧 1）：行尾直接给最高频的切换 / 重登按钮 + ⋯ 菜单。
            if (detached)
              DeckButton(
                label: s.syncReauth,
                kind: DeckButtonKind.primary,
                dense: true,
                onTap: onRelogin,
              )
            else if (active)
              DeckTag(label: s.currentTag)
            else
              DeckButton(
                label: s.switchAccount,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: onSwitch,
              ),
            _AccountMenu(actions: actions),
          ],
        ],
      ),
    );

    final color = active
        ? DeckPalette.accent.withValues(alpha: 0.07)
        : Colors.transparent;

    if (!compact) {
      return ColoredBox(color: color, child: row);
    }

    return Material(
      color: color,
      child: InkWell(
        // 点整行切换到该账号；已是当前账号时不重复触发。
        onTap: active ? null : onSwitch,
        onLongPress: () => _showAccountSheet(context, actions),
        child: row,
      ),
    );
  }

  /// 行菜单 / 手机操作表共用的动作集合，按账号状态取舍。
  List<_AccountAction> _buildActions(BuildContext context) {
    final s = context.s;
    final detached = account.isOfflineCopy;
    final server = !account.isLocal;
    return [
      if (server && !detached && active && onSync != null)
        _AccountAction(Icons.sync, s.syncNow, onSync!),
      if (detached && onRelogin != null)
        _AccountAction(Icons.lock_outline, s.syncReauth, onRelogin!),
      if (server && !detached && onDetach != null)
        _AccountAction(Icons.logout, s.logoutKeepData, onDetach!),
      _AccountAction(
        Icons.delete_outline,
        account.isLocal ? s.deleteLocalSpaceMenu : s.removeAccountAndData,
        onRemove,
        danger: true,
      ),
    ];
  }

  /// 窄屏底部操作表（设计帧 5）：触控行高 ≥52，危险操作红色，取消独立成块。
  Future<void> _showAccountSheet(
    BuildContext context,
    List<_AccountAction> actions,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (sheetContext) {
        final bottomInset = MediaQuery.viewPaddingOf(sheetContext).bottom;
        return Container(
          margin: const EdgeInsets.all(8),
          padding: EdgeInsets.fromLTRB(12, 8, 12, 10 + bottomInset * 0.4),
          decoration: BoxDecoration(
            color: DeckPalette.surfaceHi,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: DeckPalette.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  account.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: DeckPalette.faint,
                  ),
                ),
              ),
              for (var i = 0; i < actions.length; i++) ...[
                if (actions[i].danger && i > 0)
                  Divider(height: 14, color: DeckPalette.border),
                _SheetTile(
                  action: actions[i],
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    // 先关表再执行：退出 / 删除会再弹居中确认框，避免层级叠加。
                    actions[i].run();
                  },
                ),
              ],
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: DeckButton(
                  label: context.s.cancel,
                  kind: DeckButtonKind.ghost,
                  dense: false,
                  onTap: () => Navigator.of(sheetContext).pop(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 账号行的一个可执行动作（桌面菜单与手机操作表共用）。
class _AccountAction {
  const _AccountAction(this.icon, this.label, this.run, {this.danger = false});

  final IconData icon;
  final String label;
  final VoidCallback run;
  final bool danger;
}

/// 窄屏行尾的「管理」按钮：打开底部操作表。
class _ManageButton extends StatelessWidget {
  const _ManageButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
      onPressed: onTap,
      icon: Icon(Icons.more_horiz, size: 20, color: DeckPalette.sub),
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      padding: EdgeInsets.zero,
    );
  }
}

/// 底部操作表里的一行：图标 + 文案，最小高度 52。
class _SheetTile extends StatelessWidget {
  const _SheetTile({required this.action, required this.onTap});

  final _AccountAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = action.danger ? DeckPalette.danger : DeckPalette.text;
    return InkWell(
      borderRadius: DeckRadius.mdAll,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            Icon(action.icon, size: 19, color: color),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                action.label,
                style: TextStyle(fontSize: DeckType.label, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 宽屏账号行尾的 ⋯ 菜单：动作与窄屏底部操作表共用 [_AccountAction]。
class _AccountMenu extends StatelessWidget {
  const _AccountMenu({required this.actions});

  final List<_AccountAction> actions;

  @override
  Widget build(BuildContext context) {
    // 删除是红色危险项：在它前面放一条分隔线，和退出保留等常规动作隔开。
    final dangerIndex = actions.indexWhere((a) => a.danger);
    final entries = <PopupMenuEntry<int>>[];
    for (var i = 0; i < actions.length; i++) {
      if (i == dangerIndex && i > 0) {
        entries.add(const PopupMenuDivider());
      }
      final action = actions[i];
      final color = action.danger ? DeckPalette.danger : DeckPalette.text;
      entries.add(PopupMenuItem<int>(
        value: i,
        height: 38,
        child: Row(
          children: [
            Icon(action.icon, size: 16, color: color),
            const SizedBox(width: 10),
            Text(
              action.label,
              style: TextStyle(fontSize: DeckType.body, color: color),
            ),
          ],
        ),
      ));
    }

    return PopupMenuButton<int>(
      tooltip: '',
      color: DeckPalette.surfaceHi,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DeckRadius.md),
        side: BorderSide(color: DeckPalette.border),
      ),
      icon: Icon(Icons.more_horiz, size: 18, color: DeckPalette.faint),
      onSelected: (index) => actions[index].run(),
      itemBuilder: (_) => entries,
    );
  }
}
