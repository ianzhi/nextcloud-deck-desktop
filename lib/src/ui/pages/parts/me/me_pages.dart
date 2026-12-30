// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../../me_view.dart';

/// 同步：状态 + 立即同步。
/// 未读评论页：列出有未读评论的卡，按未读条数从多到少，点开进卡片详情。
class MeUnreadPage extends ConsumerWidget {
  const MeUnreadPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(unreadCommentsProvider);
    final hits = async.valueOrNull ?? const <UnreadCommentHit>[];

    if (async.isLoading && hits.isEmpty) {
      return _MePage(
        title: context.s.unreadCommentsTitle,
        children: [
          Text(context.s.loading,
              style: DeckText.body(color: DeckPalette.faint)),
        ],
      );
    }
    if (hits.isEmpty) {
      return _MePage(
        title: context.s.unreadCommentsTitle,
        children: [
          Text(context.s.unreadCommentsEmpty,
              style: DeckText.body(color: DeckPalette.sub)),
        ],
      );
    }

    return _MePage(
      title: context.s.unreadCommentsTitle,
      children: [
        for (final hit in hits)
          Padding(
            padding: const EdgeInsets.only(bottom: DeckSpace.xs),
            child: DeckSurface(
              radius: DeckRadius.md,
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              onTap: () =>
                  showCardDetail(context, board: hit.board, card: hit.card),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(hit.card.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: DeckText.label(
                                color: DeckPalette.text,
                                weight: FontWeight.w500)),
                        const SizedBox(height: DeckSpace.xxs),
                        Text(hit.board.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DeckText.micro(color: DeckPalette.faint)),
                      ],
                    ),
                  ),
                  const SizedBox(width: DeckSpace.sm),
                  DeckTag(label: context.s.unreadCommentsBadge(hit.count)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class MeSyncPage extends ConsumerWidget {
  const MeSyncPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    final failed = ref.watch(conflictsProvider).length;
    final last = sync.lastSyncedAt;
    final banner = sync.banner(context.s);
    final degraded = sync.offline || sync.serverDown;
    final parts = <String>[
      if (sync.syncing) context.s.syncing,
      if (banner != null) banner,
      if (!sync.syncing)
        last == null
            ? context.s.syncNever
            : context.s.lastSync(formatRelative(last)),
      if (sync.pending > 0) context.s.pendingSync(sync.pending),
    ];

    return _MePage(
      title: context.s.syncSection,
      children: [
        DeckSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    degraded ? Icons.cloud_off_outlined : Icons.sync,
                    size: 16,
                    color: degraded ? DeckPalette.warn : DeckPalette.sub,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      parts.join(' · '),
                      style: TextStyle(
                          fontSize: DeckType.body, color: DeckPalette.text),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              DeckButton(
                label: context.s.forceSync,
                icon: Icons.sync,
                busy: sync.syncing,
                expand: true,
                onTap: () =>
                    ref.read(syncControllerProvider.notifier).syncNow(),
              ),
              if (sync.pending > 0 || failed > 0) ...[
                const SizedBox(height: DeckSpace.md),
                DeckButton(
                  label: failed > 0
                      ? context.s.syncOverviewFailed(failed)
                      : context.s.syncOverviewPending(sync.pending),
                  kind: DeckButtonKind.secondary,
                  icon: failed > 0
                      ? Icons.error_outline
                      : Icons.cloud_upload_outlined,
                  expand: true,
                  onTap: () => showSyncDetails(context),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          context.s.syncHint,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
      ],
    );
  }
}

/// 外观：跟随系统 / 亮色 / 暗色。
class MeAppearancePage extends ConsumerWidget {
  const MeAppearancePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    return _MePage(
      title: context.s.themeSection,
      children: [
        ThemeModePicker(
          value: settings?.themeMode ?? DeckThemeMode.system,
          onChanged: (mode) =>
              ref.read(accountActionsProvider).setThemeMode(mode),
        ),
        const SizedBox(height: 12),
        Text(
          context.s.themeHint,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
        const SizedBox(height: 24),
        Text(
          context.s.accentSection,
          style: TextStyle(
            fontSize: DeckType.body,
            fontWeight: FontWeight.w600,
            color: DeckPalette.text,
          ),
        ),
        const SizedBox(height: 8),
        AccentPicker(
          value: settings?.accent ?? DeckAccent.blue,
          onChanged: (accent) =>
              ref.read(accountActionsProvider).setAccent(accent),
        ),
        const SizedBox(height: 10),
        Text(
          context.s.accentHint,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
        const SizedBox(height: 24),
        Text(
          context.s.textSizeSection,
          style: TextStyle(
            fontSize: DeckType.body,
            fontWeight: FontWeight.w600,
            color: DeckPalette.text,
          ),
        ),
        const SizedBox(height: 8),
        TextSizePicker(
          value: settings?.textSize ?? DeckTextSize.system,
          onChanged: (size) =>
              ref.read(accountActionsProvider).setTextSize(size),
        ),
        const SizedBox(height: 10),
        Text(
          context.s.textSizeHint,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
      ],
    );
  }
}

/// 语言：跟随系统 / English / 中文。
class MeLanguagePage extends ConsumerWidget {
  const MeLanguagePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    return _MePage(
      title: context.s.languageSection,
      children: [
        LanguagePicker(
          value: settings?.language ?? DeckLanguage.system,
          onChanged: (language) =>
              ref.read(accountActionsProvider).setLanguage(language),
        ),
        const SizedBox(height: 12),
        Text(
          context.s.languageHint,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
      ],
    );
  }
}

/// 关于：版本、仓库、协议；桌面版还带「检查更新」。
class MeAboutPage extends ConsumerWidget {
  const MeAboutPage({super.key});

  Future<void> _open(BuildContext context, String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final caps = ref.watch(accountCapabilitiesProvider);
    final versions = ref.watch(serverVersionsProvider);
    return _MePage(
      title: context.s.aboutSection,
      children: [
        _CellGroup(
          children: [
            _MeCell(
              icon: Icons.apps,
              title: context.s.versionLabel,
              detail: '$appName $appVersion',
              onTap: () {},
            ),
            // 服务端版本：从 capabilities 拿，拿不到就写「未获取」，不硬猜。
            // 纯本地空间没有服务器，整组不显示。
            if (caps.remoteWrites) ...[
              _MeCell(
                icon: Icons.dns_outlined,
                title: 'Nextcloud',
                detail: versions.when(
                  data: (v) => v?.nextcloud ?? context.s.serverVersionUnknown,
                  loading: () => context.s.serverVersionLoading,
                  error: (_, __) => context.s.serverVersionUnknown,
                ),
                onTap: () {},
              ),
              _MeCell(
                icon: Icons.dashboard_outlined,
                title: 'Deck',
                detail: versions.when(
                  data: (v) => v?.deck ?? context.s.serverVersionUnknown,
                  loading: () => context.s.serverVersionLoading,
                  error: (_, __) => context.s.serverVersionUnknown,
                ),
                onTap: () {},
              ),
            ],
            _MeCell(
              icon: Icons.code,
              title: context.s.repoLabel,
              detail: 'GitHub',
              external: true,
              onTap: () => _open(context, appRepoUrl),
            ),
            _MeCell(
              icon: Icons.gavel_outlined,
              title: context.s.licenseLabel,
              detail: appLicense,
              // 协议原文随包分发，本地就能看，不把人推去浏览器。
              chevron: true,
              onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => const LicensesPage(),
              )),
            ),
            _MeCell(
              icon: Icons.inventory_2_outlined,
              title: context.s.thirdPartyLabel,
              detail: context.s.thirdPartyCount(thirdPartyPackages.length),
              chevron: true,
              onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => const ThirdPartyPage(),
              )),
            ),
          ],
        ),
        // 自更新只有 macOS 有完整链路；Win/Linux 的升级归包管理器，
        // 这里不摆一个只会下载 dmg 的按钮。
        if (supportsSelfUpdate) ...[
          const SizedBox(height: 22),
          const UpdateSection(),
        ],
      ],
    );
  }
}

/// 赞赏页：一张收款码，其余的都没有。
///
/// 放在「我的」而不是浮层里：它不是常用功能，不该在每次打开时出现；
/// 也不做「跳浏览器」，扫码本来就是在手机上拿另一台设备的相机做的事。
/// 卡片本身是 [DonateCard]，跟桌面右栏的赞赏面板共用同一份。
class MeDonatePage extends StatelessWidget {
  const MeDonatePage({super.key});

  @override
  Widget build(BuildContext context) {
    return _MePage(
      title: context.s.donateSection,
      children: const [DonateCard()],
    );
  }
}
