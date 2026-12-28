// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/user_profile.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/user_status_dialog.dart';
import 'package:flutter_nc_deck/src/ui/widgets/avatar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';

/// 个人资料页（设计稿 F2 / F6）。
///
/// 桌面端是设置右侧的二级面板（[embedded]），手机是从「我的」推进来的整页。
/// 三组内容：资料、账号、存储——全部只读；顶部一块大字号身份区，把「这是谁、
/// 现在什么状态」一眼说完。底部一句说明为什么不给编辑，并给一个跳到服务器
/// 网页的入口（Nextcloud 改资料要网页端密码确认，应用密码过不了这条）。
class ProfilePage extends ConsumerWidget {
  const ProfilePage({
    super.key,
    this.embedded = false,
    this.onBack,
    this.onManageAccounts,
  });

  /// 桌面端：右栏内嵌，不套 Scaffold。
  final bool embedded;

  /// 内嵌时的返回动作（回设置页）。
  final VoidCallback? onBack;

  /// 手机上「账号管理」的入口；桌面没有（账号切换在侧栏）。
  final VoidCallback? onManageAccounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (embedded) return _ProfileBody(onBack: onBack);
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: SafeArea(
        bottom: false,
        child: _ProfileBody(
          onBack: () => Navigator.of(context).maybePop(),
          mobileBar: true,
          onManageAccounts: onManageAccounts,
        ),
      ),
    );
  }
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({
    this.onBack,
    this.mobileBar = false,
    this.onManageAccounts,
  });

  final VoidCallback? onBack;
  final bool mobileBar;
  final VoidCallback? onManageAccounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(activeAccountProvider);
    final profileAsync = ref.watch(userProfileProvider);
    final status = ref.watch(userStatusProvider).valueOrNull;

    final bar = mobileBar
        ? MobileTitleBar(
            title: context.s.profileTitle,
            leading: TitleBarAction(
              icon: Icons.arrow_back,
              tooltip: context.s.back,
              onTap: onBack ?? () {},
            ),
            actions: [
              if (onManageAccounts != null)
                TitleBarAction(
                  icon: Icons.manage_accounts_outlined,
                  tooltip: context.s.profileRowManageAccounts,
                  onTap: onManageAccounts!,
                ),
            ],
          )
        : DeckPaneHeader(
            title: context.s.profileTitle,
            subtitle: context.s.profileReadonlyMeta,
            onBack: onBack,
            padding: const EdgeInsets.only(bottom: DeckSpace.lg),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            mobileBar ? DeckSpace.xxl : DeckSpace.page.left,
            DeckSpace.xl,
            0,
            0,
          ),
          child: Padding(
            padding: EdgeInsets.only(
              right: mobileBar ? DeckSpace.xxl : DeckSpace.page.right,
            ),
            child: bar,
          ),
        ),
        Expanded(
          child: profileAsync.when(
            loading: () => const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (error, _) => EmptyHint(
              icon: Icons.cloud_off_outlined,
              title: context.s.errorProfileLoad,
              detail: '$error',
              action: DeckButton(
                label: context.s.retry,
                kind: DeckButtonKind.secondary,
                dense: true,
                onTap: () => ref.read(userProfileProvider.notifier).refresh(),
              ),
            ),
            data: (profile) => profile == null
                ? EmptyHint(
                    icon: Icons.person_outline,
                    title: context.s.notConnected,
                    detail: context.s.tapToConnect,
                  )
                : ListView(
                    padding: EdgeInsets.fromLTRB(
                      mobileBar ? DeckSpace.xxl : DeckSpace.page.left,
                      DeckSpace.md,
                      mobileBar ? DeckSpace.xxl : DeckSpace.page.right,
                      DeckSpace.xxl,
                    ),
                    children: [
                      _Identity(
                        account: account,
                        profile: profile,
                        status: status,
                        onTapStatus: () => showUserStatusDialog(context),
                      ),
                      _aboutGroup(context, profile),
                      _accountGroup(context, profile, account),
                      if (profile.quotaUsedBytes != null)
                        _storageGroup(context, profile),
                      if (onManageAccounts != null)
                        DeckGroup(
                          label: '',
                          top: DeckSpace.sm,
                          children: [
                            DeckRow(
                              icon: Icons.manage_accounts_outlined,
                              title: context.s.profileRowManageAccounts,
                              chevron: true,
                              onTap: onManageAccounts,
                            ),
                          ],
                        ),
                      const SizedBox(height: DeckSpace.xl),
                      _readonlyNote(context, account),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _aboutGroup(BuildContext context, UserProfile profile) {
    final rows = <Widget>[
      _kv(context.s.profileFieldDisplayName, profile.displayName),
      if (profile.email != null)
        _kv(context.s.profileFieldEmail, profile.email),
      if (profile.phone != null)
        _kv(context.s.profileFieldPhone, profile.phone),
      if (profile.address != null)
        _kv(context.s.profileFieldAddress, profile.address),
      if (profile.organisation != null)
        _kv(context.s.profileFieldOrganisation, profile.organisation),
      if (profile.role != null) _kv(context.s.profileFieldRole, profile.role),
      if (profile.pronouns != null)
        _kv(context.s.profileFieldPronouns, profile.pronouns),
      if (profile.website != null)
        _kv(context.s.profileFieldWebsite, profile.website),
      if (profile.twitter != null)
        _kv(context.s.profileFieldTwitter, profile.twitter),
      if (profile.bluesky != null)
        _kv(context.s.profileFieldBluesky, profile.bluesky),
      if (profile.fediverse != null)
        _kv(context.s.profileFieldFediverse, profile.fediverse),
      if (profile.headline != null)
        _kv(context.s.profileFieldHeadline, profile.headline),
      if (profile.biography != null)
        _kv(context.s.profileFieldBiography, profile.biography),
    ];
    return DeckGroup(
      label: context.s.profileGroupAbout,
      children: rows.isEmpty
          ? [
              Padding(
                padding: const EdgeInsets.all(DeckSpace.xl),
                child: Text(
                  context.s.profileEmpty,
                  style: DeckText.body(color: DeckPalette.faint),
                ),
              ),
            ]
          : rows,
    );
  }

  Widget _accountGroup(
    BuildContext context,
    UserProfile profile,
    DeckAccount? account,
  ) {
    final groups = profile.groups;
    final language = [
      if (profile.language != null) profile.language!,
      if (profile.timezone != null) profile.timezone!,
    ].join(' · ');
    return DeckGroup(
      label: context.s.profileGroupAccount,
      children: [
        _kv(
          context.s.profileFieldGroups,
          groups.isEmpty ? '—' : groups.join(' · '),
        ),
        if (language.isNotEmpty) _kv(context.s.profileFieldLanguage, language),
        if (profile.lastLogin != null)
          _kv(
            context.s.profileFieldLastLogin,
            formatRelative(profile.lastLogin!),
          ),
      ],
    );
  }

  Widget _storageGroup(BuildContext context, UserProfile profile) {
    final used = profile.quotaUsedBytes ?? 0;
    final ratio = profile.quotaRatio;
    return DeckGroup(
      label: context.s.profileGroupStorage,
      children: [
        Padding(
          padding: const EdgeInsets.all(DeckSpace.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    formatByteSize(used),
                    style: DeckText.title(color: DeckPalette.text)
                        .copyWith(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(width: DeckSpace.md),
                  Expanded(
                    child: Text(
                      profile.quotaUnlimited
                          ? '${context.s.profileQuotaUsed} · ${context.s.profileQuotaUnlimited}'
                          : '${context.s.profileQuotaUsed} · ${formatByteSize(profile.quotaTotalBytes!)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckText.caption(color: DeckPalette.faint),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DeckSpace.lg),
              ClipRRect(
                borderRadius: DeckRadius.xsAll,
                child: LinearProgressIndicator(
                  value: ratio ?? 1,
                  minHeight: 6,
                  backgroundColor: DeckPalette.surfaceHi,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    ratio == null
                        ? DeckPalette.sub.withValues(alpha: 0.35)
                        : DeckPalette.accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 改不了的理由 + 一个跳到服务器网页的按钮。
  Widget _readonlyNote(BuildContext context, DeckAccount? account) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xl, DeckSpace.xl, DeckSpace.xl, DeckSpace.xl),
      decoration: BoxDecoration(
        color: DeckPalette.warn.withValues(alpha: 0.10),
        borderRadius: DeckRadius.lgAll,
        border: Border.all(color: DeckPalette.warn.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 15, color: DeckPalette.warn),
              const SizedBox(width: DeckSpace.md),
              Expanded(
                child: Text(
                  context.s.profileLockNote,
                  style: DeckText.caption(color: DeckPalette.sub)
                      .copyWith(height: 1.65),
                ),
              ),
            ],
          ),
          const SizedBox(height: DeckSpace.md),
          Align(
            alignment: Alignment.centerLeft,
            child: DeckButton(
              label: context.s.profileEditOnServer,
              icon: Icons.open_in_new,
              kind: DeckButtonKind.secondary,
              dense: true,
              onTap: account == null
                  ? null
                  : () => launchUrl(
                        Uri.parse('${account.baseUrl}/index.php/settings/user'),
                        mode: LaunchMode.externalApplication,
                      ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kv(String label, String? value) =>
      _ProfileKv(label: label, value: value);
}

/// 资料页顶部那块身份区：大头像 + 名字 + uid@主机 + 状态/消息徽标。
class _Identity extends StatelessWidget {
  const _Identity({
    required this.account,
    required this.profile,
    required this.status,
    required this.onTapStatus,
  });

  final DeckAccount? account;
  final UserProfile profile;
  final UserStatus? status;
  final VoidCallback onTapStatus;

  @override
  Widget build(BuildContext context) {
    final message = status?.hasMessage == true
        ? '${status!.icon ?? ''}${status!.message}'.trim()
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            UserAvatar(
              account: account,
              uid: profile.id,
              displayName: profile.displayName,
              size: 64,
            ),
            const SizedBox(width: DeckSpace.xl),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    profile.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: DeckPalette.text,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      profile.id,
                      if (account != null) account!.host,
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DeckText.caption(color: DeckPalette.faint),
                  ),
                  const SizedBox(height: DeckSpace.lg),
                  Wrap(
                    spacing: DeckSpace.sm,
                    runSpacing: DeckSpace.xs,
                    children: [
                      if (status != null)
                        PresencePill(
                          presence: status!.presence,
                          onTap: onTapStatus,
                        ),
                      if (message != null)
                        PresencePill(
                          label: message,
                          onTap: onTapStatus,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: DeckSpace.xl),
        DeckHairline(color: DeckPalette.border),
      ],
    );
  }
}

/// 资料行：左边固定宽度字段名，右边值（可换行）。
class _ProfileKv extends StatelessWidget {
  const _ProfileKv({required this.label, required this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xl, DeckSpace.lg, DeckSpace.xl, DeckSpace.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: DeckText.caption(color: DeckPalette.faint),
            ),
          ),
          const SizedBox(width: DeckSpace.md),
          Expanded(
            child: Text(
              value ?? '—',
              style: DeckText.body(color: DeckPalette.text),
            ),
          ),
        ],
      ),
    );
  }
}

/// 字节数 → 人读的大小（`2.14 GB`）。配额这种量级只看三位有效数字就够。
String formatByteSize(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = unit == 0 || value >= 100 ? 0 : (value >= 10 ? 1 : 2);
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}
