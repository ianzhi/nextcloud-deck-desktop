// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../../settings_view.dart';

/// 设置页第一组「账号」（设计稿 F1）。
///
/// 四行：身份行（进个人资料页）、在线状态、状态消息、头像。
/// 只放「服务器上关于我」的东西——本机偏好都在下面的外观/语言组里，
/// 别把两类设置混在一张卡里。
///
/// 状态这两行读的是 [userStatusProvider]：进到设置页才会拉一次，
/// 启动和切看板都不碰；拉不到就显示「—」，不挡其他设置项。
class AccountSettingsGroup extends ConsumerWidget {
  const AccountSettingsGroup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(activeAccountProvider);
    final status = ref.watch(userStatusProvider).valueOrNull;
    final message = status == null || !status.hasMessage
        ? null
        : '${status.icon ?? ''}${status.message}'.trim();

    return DeckGroup(
      label: context.s.accountSection,
      hint: context.s.accountSectionHint,
      top: 0,
      children: [
        _ProfileEntryRow(
          account: account,
          status: status,
          onTap: () =>
              ref.read(panelViewProvider.notifier).state = PanelView.profile,
        ),
        DeckRow(
          icon: Icons.brightness_1_outlined,
          title: context.s.profileRowOnlineStatus,
          trailing: status == null
              ? null
              : PresencePill(presence: status.presence, dense: true),
          onTap: () => showUserStatusDialog(context),
        ),
        DeckRow(
          icon: Icons.chat_bubble_outline,
          title: context.s.profileRowStatusMessage,
          trailing: Text(
            message ?? context.s.none,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DeckText.caption(color: DeckPalette.faint),
          ),
          onTap: () => showUserStatusDialog(context),
        ),
        DeckRow(
          icon: Icons.image_outlined,
          title: context.s.profileRowAvatar,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.s.profileRowAvatarChange,
                style: DeckText.caption(color: DeckPalette.faint),
              ),
              const SizedBox(width: DeckSpace.xs),
              Icon(Icons.chevron_right, size: 16, color: DeckPalette.faint),
            ],
          ),
          onTap: () => showAvatarDialog(context),
        ),
      ],
    );
  }
}

/// 身份行：头像 + 名字 + 用户@主机 + 当前状态，点进个人资料页。
///
/// 比 [DeckRow] 高一些（64）：这一行是全组唯一带脸的，压到 48 会让头像和
/// 下面几行的图标挤成一排、层级看不出来。
class _ProfileEntryRow extends StatelessWidget {
  const _ProfileEntryRow({
    required this.account,
    required this.status,
    required this.onTap,
  });

  final DeckAccount? account;
  final UserStatus? status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final current = account;
    return MouseRegion(
      cursor: DeckCursor.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(
              horizontal: DeckSpace.xl, vertical: DeckSpace.md),
          child: Row(
            children: [
              if (current != null)
                AccountAvatar(account: current, size: 36)
              else
                Icon(Icons.cloud_off_outlined,
                    size: 20, color: DeckPalette.faint),
              const SizedBox(width: DeckSpace.xl),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      current?.label ?? context.s.notConnected,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckText.label(color: DeckPalette.text)
                          .copyWith(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      current == null
                          ? context.s.tapToConnect
                          : '${current.username} @ ${current.host}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DeckText.caption(color: DeckPalette.faint),
                    ),
                  ],
                ),
              ),
              if (status != null) ...[
                const SizedBox(width: DeckSpace.sm),
                PresencePill(presence: status!.presence, dense: true),
              ],
              const SizedBox(width: DeckSpace.xs),
              Icon(Icons.chevron_right, size: 16, color: DeckPalette.faint),
            ],
          ),
        ),
      ),
    );
  }
}
