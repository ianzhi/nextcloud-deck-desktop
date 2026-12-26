// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/feedback.dart';
import 'package:flutter_nc_deck/src/core/platform.dart';
import 'package:flutter_nc_deck/src/core/third_party.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/updater_state.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/calendar_settings_group.dart';
import 'package:flutter_nc_deck/src/ui/features/account/donate_dialog.dart';
import 'package:flutter_nc_deck/src/ui/features/account/log_settings_group.dart';
import 'package:flutter_nc_deck/src/ui/pages/feedback_page.dart';
import 'package:flutter_nc_deck/src/ui/pages/notifications_settings_page.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/avatar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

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
    final meta = [
      if (active != null) active.host,
      if (active != null) active.username,
      'v$appVersion',
    ].join(' · ');

    return SingleChildScrollView(
      padding:
          compact ? const EdgeInsets.fromLTRB(16, 18, 16, 30) : DeckSpace.page,
      // 设置页跟「内容宽度」走：定宽居中、全宽拉满，和列表页同一口径。
      child: DeckPageWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 文档型页面（设置、许可协议这些）用 20 号页标题 + 同行灰字说明，
            // 和看板/列表页那条 56 高的横带区分开：层级不同，规格才不同。
            DeckPaneHeader(
              title: context.s.settings,
              subtitle: meta,
              padding: const EdgeInsets.only(bottom: DeckSpace.lg),
            ),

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

            const NotificationSettingsBody(),

            const CalendarSettingsGroup(),

            const LogSettingsGroup(),

            const _SyncSection(),

            DeckGroup(
              label: context.s.feedbackSection,
              hint: context.s.settingsGroupFeedback,
              children: [
                DeckRow(
                  icon: Icons.bug_report_outlined,
                  title: context.s.feedbackSubmit,
                  hint: context.s.feedbackIntro,
                  trailing: Icon(Icons.open_in_new,
                      size: 14, color: DeckPalette.faint),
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
                  onTap: () => ref.read(panelViewProvider.notifier).state =
                      PanelView.licenses,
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
          ],
        ),
      ),
    );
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
          AccountAvatar(account: account, size: 28),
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
                  '${account.username} @ ${account.host}',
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

/// 三选一的语言开关：跟随系统 / English / 中文。
///
/// 语言名字用自己的语言写（English、中文），不随界面语言变，用户才能认出来。
/// 三选一的分段开关：外观与语言共用。
///
/// 指针是手型，否则 macOS 上完全看不出这是一排可以点的东西。
class _SegmentedChoice<T> extends StatelessWidget {
  const _SegmentedChoice({
    required this.values,
    required this.value,
    required this.iconOf,
    required this.labelOf,
    required this.onChanged,
  });

  final List<T> values;
  final T value;
  final IconData Function(T) iconOf;
  final String Function(BuildContext, T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return DeckSegmented<T>(
      values: values,
      value: value,
      iconOf: iconOf,
      labelOf: labelOf,
      onChanged: onChanged,
      size: DeckSegSize.regular,
      tone: DeckSegTone.accent,
      fill: true,
    );
  }
}

class LanguagePicker extends StatelessWidget {
  const LanguagePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckLanguage value;
  final ValueChanged<DeckLanguage> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SegmentedChoice<DeckLanguage>(
      values: DeckLanguage.values,
      value: value,
      onChanged: onChanged,
      iconOf: (language) => switch (language) {
        DeckLanguage.system => Icons.translate,
        DeckLanguage.en => Icons.language,
        DeckLanguage.zh => Icons.language,
      },
      labelOf: (context, language) => switch (language) {
        DeckLanguage.system => context.s.languageSystem,
        DeckLanguage.en => context.s.languageEnglish,
        DeckLanguage.zh => context.s.languageChinese,
      },
    );
  }
}

/// 列表页内容宽度：定宽居中 / 全宽拉满。
///
/// 只有两项，直接复用分段开关；图标用「居中」和「两端对齐」的排版符号，
/// 一眼能看出是行宽而不是字号。
class ContentWidthPicker extends StatelessWidget {
  const ContentWidthPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckContentWidth value;
  final ValueChanged<DeckContentWidth> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SegmentedChoice<DeckContentWidth>(
      values: DeckContentWidth.values,
      value: value,
      onChanged: onChanged,
      iconOf: (width) => switch (width) {
        DeckContentWidth.fixed => Icons.format_align_center,
        DeckContentWidth.full => Icons.format_align_justify,
      },
      labelOf: (context, width) => switch (width) {
        DeckContentWidth.fixed => context.s.contentWidthFixed,
        DeckContentWidth.full => context.s.contentWidthFull,
      },
    );
  }
}

/// 文字大小：跟随系统 / 小 / 标准 / 大 / 特大。
///
/// 五档用五个逐渐变大的「A」表示，比五个中文标签省地方，也更接近系统设置里
/// 的字号选择；选中项用强调色块标出来。
class TextSizePicker extends StatelessWidget {
  const TextSizePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckTextSize value;
  final ValueChanged<DeckTextSize> onChanged;

  static const _aSize = {
    DeckTextSize.small: 12.0,
    DeckTextSize.standard: 15.0,
    DeckTextSize.large: 18.0,
    DeckTextSize.xlarge: 21.0,
  };

  static String _label(BuildContext context, DeckTextSize size) =>
      switch (size) {
        DeckTextSize.system => context.s.textSizeSystem,
        DeckTextSize.small => context.s.textSizeSmall,
        DeckTextSize.standard => context.s.textSizeStandard,
        DeckTextSize.large => context.s.textSizeLarge,
        DeckTextSize.xlarge => context.s.textSizeXLarge,
      };

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final size in DeckTextSize.values)
            Expanded(
              child: Tooltip(
                message: _label(context, size),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Semantics(
                    selected: size == value,
                    label: _label(context, size),
                    child: GestureDetector(
                      onTap: () => onChanged(size),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        height: 38,
                        decoration: BoxDecoration(
                          color: size == value
                              ? DeckPalette.accent.withValues(alpha: 0.16)
                              : Colors.transparent,
                          borderRadius: DeckRadius.smAll,
                        ),
                        alignment: Alignment.center,
                        child: size == DeckTextSize.system
                            ? Icon(
                                Icons.text_fields,
                                size: 16,
                                color: size == value
                                    ? DeckPalette.accent
                                    : DeckPalette.sub,
                              )
                            : Text(
                                'A',
                                style: TextStyle(
                                  fontSize: _aSize[size]! - 2,
                                  fontWeight: FontWeight.w600,
                                  color: size == value
                                      ? DeckPalette.accent
                                      : DeckPalette.sub,
                                ),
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

/// 外观：跟随系统 / 亮色 / 暗色。
class ThemeModePicker extends StatelessWidget {
  const ThemeModePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckThemeMode value;
  final ValueChanged<DeckThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SegmentedChoice<DeckThemeMode>(
      values: DeckThemeMode.values,
      value: value,
      onChanged: onChanged,
      iconOf: (mode) => switch (mode) {
        DeckThemeMode.system => Icons.brightness_auto,
        DeckThemeMode.light => Icons.light_mode_outlined,
        DeckThemeMode.dark => Icons.dark_mode_outlined,
      },
      labelOf: (context, mode) => switch (mode) {
        DeckThemeMode.system => context.s.themeSystem,
        DeckThemeMode.light => context.s.themeLight,
        DeckThemeMode.dark => context.s.themeDark,
      },
    );
  }
}

/// 主题色：六个强调色圆点，选中那个套一圈描边。
///
/// 只换强调色不动底色，所以这里用实色圆点而不是「预览整页」——
/// 用户一眼看到的就是按钮、链接、选中态会变成的那一支颜色。
class AccentPicker extends StatelessWidget {
  const AccentPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckAccent value;
  final ValueChanged<DeckAccent> onChanged;

  static String _label(BuildContext context, DeckAccent accent) =>
      switch (accent) {
        DeckAccent.blue => context.s.accentBlue,
        DeckAccent.teal => context.s.accentTeal,
        DeckAccent.green => context.s.accentGreen,
        DeckAccent.amber => context.s.accentAmber,
        DeckAccent.purple => context.s.accentPurple,
        DeckAccent.pink => context.s.accentPink,
      };

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final accent in DeckAccent.values)
            Tooltip(
              message: _label(context, accent),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Semantics(
                  selected: accent == value,
                  label: _label(context, accent),
                  button: true,
                  child: GestureDetector(
                    onTap: () => onChanged(accent),
                    behavior: HitTestBehavior.opaque,
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Center(
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: DeckPalette.accentColor(accent,
                                dark: DeckPalette.isDark),
                            shape: BoxShape.circle,
                            border: accent == value
                                ? Border.all(color: DeckPalette.text, width: 2)
                                : null,
                          ),
                          child: accent == value
                              ? Icon(
                                  Icons.check,
                                  size: 15,
                                  color: DeckPalette.isDark
                                      ? Colors.black.withValues(alpha: 0.55)
                                      : Colors.white,
                                )
                              : null,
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

class UpdateSection extends ConsumerWidget {
  const UpdateSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);

    return DeckGroup(
      label: context.s.updateSection,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // —— 状态文案 ——
              Text(
                switch (state.stage) {
                  UpdateStage.checking => context.s.updateChecking,
                  UpdateStage.upToDate => context.s.updateLatest,
                  UpdateStage.available => context.s.updateAvailable(
                      state.release?.version ?? '',
                      state.release?.sizeText ?? ''),
                  UpdateStage.downloading => context.s
                      .updateInstallPercent((state.progress * 100).round()),
                  UpdateStage.installing => context.s.updateInstalling,
                  UpdateStage.failed =>
                    state.error ?? context.s.updateFailedPlain,
                  UpdateStage.idle => context.s
                      .lastCheckedLabel(_lastCheckedText(state.lastChecked)),
                },
                style: TextStyle(
                  fontSize: DeckType.caption,
                  color: state.stage == UpdateStage.failed
                      ? DeckPalette.danger
                      : DeckPalette.sub,
                  height: 1.5,
                ),
              ),

              if (state.stage == UpdateStage.downloading) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: DeckRadius.xsAll,
                  child: LinearProgressIndicator(
                    value: state.progress,
                    minHeight: 4,
                    backgroundColor: DeckPalette.surface,
                    color: DeckPalette.accent,
                  ),
                ),
              ],

              if (state.stage == UpdateStage.installing) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: DeckRadius.xsAll,
                  child: LinearProgressIndicator(
                    minHeight: 4,
                    backgroundColor: DeckPalette.surface,
                    color: DeckPalette.accent,
                  ),
                ),
              ],

              // —— 更新说明 ——
              if (state.release != null &&
                  state.stage == UpdateStage.available) ...[
                const SizedBox(height: 10),
                DeckSurface(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.s.updateNotes(state.release!.version),
                        style: TextStyle(
                          fontSize: DeckType.caption,
                          fontWeight: FontWeight.w600,
                          color: DeckPalette.text,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _excerpt(state.release!.notes),
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: DeckType.caption,
                          color: DeckPalette.sub,
                          height: 1.55,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 10),
              Row(
                children: [
                  if (state.stage == UpdateStage.available)
                    DeckButton(
                      label: context.s.updateDownloadAndInstall,
                      icon: Icons.system_update_alt,
                      dense: true,
                      onTap: () => controller.install(),
                    )
                  else if (state.stage == UpdateStage.downloading)
                    DeckButton(
                      label: context.s.cancel,
                      kind: DeckButtonKind.ghost,
                      dense: true,
                      onTap: controller.cancel,
                    )
                  else
                    DeckButton(
                      label: context.s.updateCheck,
                      icon: Icons.refresh,
                      kind: DeckButtonKind.ghost,
                      dense: true,
                      onTap:
                          state.busy ? null : () => controller.checkManually(),
                    ),
                  const Spacer(),
                  DeckButton(
                    label: context.s.updateAllVersions,
                    kind: DeckButtonKind.ghost,
                    dense: true,
                    onTap: () => launchUrl(
                      Uri.parse(
                          'https://github.com/ianzhi/nextcloud-deck-desktop/releases'),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
                ],
              ),
              Text(
                context.s.updateIntro,
                style: TextStyle(
                    fontSize: DeckType.micro,
                    color: DeckPalette.faint,
                    height: 1.5),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _lastCheckedText(DateTime? at) {
    final s = DeckStrings.current;
    if (at == null) return s.updateNothingChecked;
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return s.justNow;
    if (diff.inHours < 1) return s.minutesAgo(diff.inMinutes);
    if (diff.inDays < 1) return s.hoursAgo(diff.inHours);
    return s.daysAgo(diff.inDays);
  }

  /// Release 正文是 Markdown，这里只取纯文本的前几行，不引一个 Markdown 渲染器。
  static String _excerpt(String notes) {
    final lines = notes
        .split('\n')
        .map((l) => l.replaceAll(RegExp(r'^[#>*\-+\s]+'), '').trim())
        .where((l) => l.isNotEmpty && !l.startsWith('**Deck Desktop'))
        .take(8)
        .toList();
    return lines.isEmpty ? DeckStrings.current.updateNoNotes : lines.join('\n');
  }
}

/// 同步分组：显示当前同步状态，并提供「立即同步」——推本地改动、拉服务器数据。
class _SyncSection extends ConsumerWidget {
  const _SyncSection();

  static String _ago(DateTime at) {
    final s = DeckStrings.current;
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 1) return s.justNow;
    if (diff.inMinutes < 60) return s.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return s.hoursAgo(diff.inHours);
    return s.daysAgo(diff.inDays);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    final last = sync.lastSyncedAt;

    final banner = sync.banner(context.s);
    final status = <String>[
      if (sync.syncing) context.s.syncing,
      if (banner != null) banner,
      if (last != null && !sync.syncing) context.s.lastSync(_ago(last)),
      if (sync.pending > 0) context.s.pendingSync(sync.pending),
    ];
    final text = status.isEmpty ? context.s.syncNever : status.join(' · ');

    return DeckGroup(
      label: context.s.syncSection,
      hint: context.s.settingsGroupSync,
      children: [
        DeckRow(
          icon: Icons.sync,
          title: context.s.syncNow,
          hint: text,
          trailing: sync.syncing
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(Icons.refresh, size: 14, color: DeckPalette.faint),
          onTap: () {
            ref.read(panelErrorProvider.notifier).state = null;
            ref.read(syncControllerProvider.notifier).syncNow();
          },
        ),
      ],
    );
  }
}

/// 一行「当前值 + 箭头」，点开一个下拉让用户选。
///
/// 设计稿 04 帧里主题、文字大小、界面语言都是这种形态：不在行内铺一整条
/// 分段控件，因为五档字号铺开就是一条占满宽度的长条，一行行读下来很吵。
class _PickRow<T> extends StatefulWidget {
  const _PickRow({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
    required this.value,
    required this.options,
    required this.labelOf,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final T value;
  final List<T> options;
  final String Function(BuildContext, T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  State<_PickRow<T>> createState() => _PickRowState<T>();
}

class _PickRowState<T> extends State<_PickRow<T>> {
  /// 自己持有控制器：按钮的 context 在 MenuAnchor 之上，maybeOf 查不到。
  final MenuController _controller = MenuController();

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      controller: _controller,
      alignmentOffset: const Offset(0, 4),
      style: MenuStyle(
        alignment: Alignment.bottomRight,
        backgroundColor: WidgetStatePropertyAll(DeckPalette.surface),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(12),
        padding: WidgetStatePropertyAll(EdgeInsets.all(4)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
        ),
      ),
      menuChildren: [
        for (final option in widget.options)
          _MenuOption(
            label: widget.labelOf(context, option),
            selected: option == widget.value,
            onTap: () {
              widget.onChanged(option);
              _controller.close();
            },
          ),
      ],
      child: DeckRow(
        icon: widget.icon,
        title: widget.title,
        hint: widget.hint,
        chevron: true,
        trailing: Text(
          widget.labelOf(context, widget.value),
          style:
              TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
        ),
        onTap: () =>
            _controller.isOpen ? _controller.close() : _controller.open(),
      ),
    );
  }
}

/// 下拉里的一项：选中的前面打勾，宽度固定，读起来不跳。
class _MenuOption extends StatelessWidget {
  const _MenuOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 148),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            children: [
              SizedBox(
                width: 16,
                child: selected
                    ? Icon(Icons.check, size: 14, color: DeckPalette.accent)
                    : null,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: DeckType.body,
                  color: selected ? DeckPalette.text : DeckPalette.sub,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 行内小分段：定宽 / 全宽这种只有两三个选项、又要在行尾说清楚的开关。

class _Swatches extends StatelessWidget {
  const _Swatches({required this.value, required this.onChanged});

  final DeckAccent value;
  final ValueChanged<DeckAccent> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final accent in DeckAccent.values)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(accent),
                child: Semantics(
                  selected: accent == value,
                  button: true,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: DeckPalette.accentColor(accent,
                          dark: DeckPalette.isDark),
                      shape: BoxShape.circle,
                      border: accent == value
                          ? Border.all(color: DeckPalette.text, width: 1.5)
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
