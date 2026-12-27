// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../../settings_view.dart';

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
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(12),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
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
