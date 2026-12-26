// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 看板设置。
///
/// Deck 的板级能力散在几个路由上（标签、ACL、config），但用户只认「这个板
/// 的设置」这一个入口，所以统一收在这里，按分区往下加。
Future<void> showBoardSettings(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
) async {
  await showDialog<void>(
    context: context,
    builder: (_) => _BoardSettingsDialog(board: board),
  );
}

class _BoardSettingsDialog extends ConsumerWidget {
  const _BoardSettingsDialog({required this.board});

  final DeckBoard board;

  /// 每次操作后重新拉一遍板详情：标签/权限的写接口都只回自己那一段，
  /// 与其在本地拼，不如让服务端说了算。
  Future<void> _afterChange(WidgetRef ref) async {
    ref.invalidate(boardProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 对话框里的 board 用内存里的最新版本，删完标签立刻消失。
    final live = ref.watch(boardProvider).valueOrNull;
    final current = live != null && live.id == board.id ? live : board;

    return AlertDialog(
      backgroundColor: DeckPalette.surface,
      titlePadding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, DeckSpace.xxl, DeckSpace.md, 0),
      title: Row(
        children: [
          Expanded(
            child: Text(
              context.s.boardSettings,
              style: DeckText.label(
                  color: DeckPalette.text, weight: FontWeight.w600),
            ),
          ),
          IconBtn(
            icon: Icons.close,
            tooltip: context.s.cancel,
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 没有管理权就整段不显示：服务端也会 403，也没有可看的操作。
              if (current.canManage)
                _MembersSection(
                  board: current,
                  onChanged: () => _afterChange(ref),
                ),
              _LabelsSection(
                board: current,
                onChanged: () => _afterChange(ref),
              ),
              // 改板设置要管理权限，服务端对普通成员也是 403。
              if (current.canManage)
                _ReminderSection(
                  board: current,
                  onChanged: () => _afterChange(ref),
                ),
            ],
          ),
        ),
      ),
      actionsPadding:
          const EdgeInsets.fromLTRB(0, 0, DeckSpace.md, DeckSpace.md),
      actions: [
        DeckButton(
          label: context.s.close,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

/// 标签分区：列出板上标签，支持新建 / 改名换色 / 删除。
class _LabelsSection extends ConsumerWidget {
  const _LabelsSection({required this.board, required this.onChanged});

  final DeckBoard board;
  final VoidCallback onChanged;

  Future<void> _edit(BuildContext context, WidgetRef ref,
      {DeckLabel? label}) async {
    final result = await _showLabelEditor(context, label: label);
    if (result == null) return;
    final actions = ref.read(deckActionsProvider);
    final ok = label == null
        ? await actions.createBoardLabel(board, result.$1, result.$2)
        : await actions.updateBoardLabel(board, label,
            title: result.$1, color: result.$2);
    if (ok) onChanged();
  }

  Future<void> _delete(
      BuildContext context, WidgetRef ref, DeckLabel label) async {
    final ok = await confirm(
      context,
      title: context.s.deleteLabelTitle(label.title),
      detail: context.s.deleteLabelDetail,
      danger: true,
    );
    if (!ok) return;
    final done =
        await ref.read(deckActionsProvider).deleteBoardLabel(board, label);
    if (done) onChanged();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 没有管理权就别显示改名/删除，服务端也会 403。
    final editable = board.permissions.edit || board.permissions.manage;
    return DeckSection(
      title: context.s.labelsSection,
      description: board.labels.isEmpty ? context.s.noLabelsInBoard : null,
      trailing: editable
          ? DeckButton(
              label: context.s.newLabel,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: () => _edit(context, ref),
            )
          : null,
      children: [
        for (final label in board.labels)
          Padding(
            padding: const EdgeInsets.only(bottom: DeckSpace.xs),
            child: DeckSurface(
              radius: DeckRadius.md,
              padding: const EdgeInsets.fromLTRB(
                  DeckSpace.xl, DeckSpace.md, DeckSpace.md, DeckSpace.md),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: label.uiColor,
                      borderRadius: DeckRadius.xsAll,
                    ),
                  ),
                  const SizedBox(width: DeckSpace.lg),
                  Expanded(
                    child: Text(
                      label.title,
                      style: DeckText.label(color: DeckPalette.text),
                    ),
                  ),
                  if (editable) ...[
                    IconBtn(
                      icon: Icons.edit_outlined,
                      tooltip: context.s.editLabel,
                      onTap: () => _edit(context, ref, label: label),
                    ),
                    IconBtn(
                      icon: Icons.delete_outline,
                      tooltip: context.s.deleteLabelTitle(label.title),
                      color: DeckPalette.danger,
                      onTap: () => _delete(context, ref, label),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// 标签编辑器：名称 + 颜色（6 位十六进制）。返回 `(title, color)`。
Future<(String, String)?> _showLabelEditor(
  BuildContext context, {
  DeckLabel? label,
}) async {
  final titleController = TextEditingController(text: label?.title ?? '');
  final colorController =
      TextEditingController(text: label?.color.replaceAll('#', '') ?? '');
  final result = await showDialog<(String, String)>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: DeckPalette.surface,
      title: Text(
        label == null ? context.s.newLabel : context.s.editLabel,
        style: DeckText.label(color: DeckPalette.text, weight: FontWeight.w600),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DeckField(
            controller: titleController,
            autofocus: true,
            hint: context.s.labelNameHint,
          ),
          const SizedBox(height: DeckSpace.lg),
          DeckField(
            controller: colorController,
            hint: context.s.labelColorHint,
          ),
        ],
      ),
      actions: [
        DeckButton(
          label: context.s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
        DeckButton(
          label: context.s.ok,
          dense: true,
          onTap: () {
            final title = titleController.text.trim();
            if (title.isEmpty) return;
            final color = colorController.text.trim();
            Navigator.of(context)
                .pop((title, color.isEmpty ? 'FF7A66' : color));
          },
        ),
      ],
    ),
  );
  titleController.dispose();
  colorController.dispose();
  return result;
}

/// 成员与权限分区：列出现有 ACL，三个开关直接改，右上角加人。
class _MembersSection extends ConsumerStatefulWidget {
  const _MembersSection({required this.board, required this.onChanged});

  final DeckBoard board;
  final VoidCallback onChanged;

  @override
  ConsumerState<_MembersSection> createState() => _MembersSectionState();
}

class _MembersSectionState extends ConsumerState<_MembersSection> {
  /// 正在提交的 ACL id：开关点下去到刷新回来之间先禁用，避免连点打乱状态。
  final Set<int> _busy = {};

  Future<void> _toggle(
    DeckAcl acl, {
    bool? edit,
    bool? share,
    bool? manage,
  }) async {
    setState(() => _busy.add(acl.id));
    final ok = await ref.read(deckActionsProvider).updateBoardMember(
          widget.board,
          acl,
          edit: edit ?? acl.permissionEdit,
          share: share ?? acl.permissionShare,
          manage: manage ?? acl.permissionManage,
        );
    if (!mounted) return;
    setState(() => _busy.remove(acl.id));
    if (ok) widget.onChanged();
  }

  Future<void> _remove(DeckAcl acl) async {
    final ok = await confirm(
      context,
      title: context.s.removeMemberTitle(acl.displayName),
      detail: context.s.removeMemberDetail,
      danger: true,
    );
    if (!ok) return;
    final done = await ref
        .read(deckActionsProvider)
        .removeBoardMember(widget.board, acl);
    if (done) widget.onChanged();
  }

  Future<void> _add() async {
    final sharee = await _showMemberSearch(context, ref);
    if (sharee == null) return;
    final ok = await ref
        .read(deckActionsProvider)
        .addBoardMember(widget.board, sharee);
    if (ok) widget.onChanged();
  }

  String _typeLabel(BuildContext context, DeckAclType type) => switch (type) {
        DeckAclType.user => context.s.shareeUser,
        DeckAclType.group => context.s.shareeGroup,
        DeckAclType.circle => context.s.shareeCircle,
      };

  @override
  Widget build(BuildContext context) {
    final board = widget.board;
    final shareEditable = board.canShare;
    return DeckSection(
      title: context.s.membersSection,
      description: board.acl.isEmpty ? context.s.noMembersInBoard : null,
      trailing: DeckButton(
        label: context.s.addMember,
        kind: DeckButtonKind.ghost,
        dense: true,
        onTap: _add,
      ),
      children: [
        for (final acl in board.acl)
          Padding(
            padding: const EdgeInsets.only(bottom: DeckSpace.xs),
            child: DeckSurface(
              radius: DeckRadius.md,
              padding: const EdgeInsets.fromLTRB(
                  DeckSpace.xl, DeckSpace.sm, DeckSpace.md, DeckSpace.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _MemberAvatar(name: acl.displayName),
                      const SizedBox(width: DeckSpace.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              acl.displayName,
                              style: DeckText.label(
                                  color: DeckPalette.text,
                                  weight: FontWeight.w500),
                            ),
                            Text(
                              '${_typeLabel(context, acl.type)}'
                              '${acl.isOwner ? ' · ${context.s.memberOwner}' : ''}',
                              style: DeckText.micro(color: DeckPalette.faint),
                            ),
                          ],
                        ),
                      ),
                      // 拥有者的权限由服务端锁死，不提供移除。
                      if (!acl.isOwner)
                        IconBtn(
                          icon: Icons.person_remove_outlined,
                          tooltip: context.s.removeMemberTitle(acl.displayName),
                          color: DeckPalette.danger,
                          onTap: () => _remove(acl),
                        ),
                    ],
                  ),
                  if (!acl.isOwner) ...[
                    const SizedBox(height: DeckSpace.xxs),
                    Wrap(
                      spacing: DeckSpace.lg,
                      children: [
                        _PermissionSwitch(
                          label: context.s.permissionEdit,
                          value: acl.permissionEdit,
                          enabled: !_busy.contains(acl.id),
                          onChanged: (v) => _toggle(acl, edit: v),
                        ),
                        _PermissionSwitch(
                          label: context.s.permissionShare,
                          value: acl.permissionShare,
                          // 自己能「再分享」才谈得上把这份权利转给下级。
                          enabled: shareEditable && !_busy.contains(acl.id),
                          onChanged: (v) => _toggle(acl, share: v),
                        ),
                        _PermissionSwitch(
                          label: context.s.permissionManage,
                          value: acl.permissionManage,
                          enabled: !_busy.contains(acl.id),
                          onChanged: (v) => _toggle(acl, manage: v),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// 提醒与日历：到期提醒三档 + 日历同步开关。
///
/// 值以 config 路由回读的为准（板详情里不一定带 `settings` 段），读不到就退回
/// 板详情里那份。开关点下去先禁用自己，等回读回来再放开，避免连点打乱状态。
class _ReminderSection extends ConsumerStatefulWidget {
  const _ReminderSection({required this.board, required this.onChanged});

  final DeckBoard board;
  final VoidCallback onChanged;

  @override
  ConsumerState<_ReminderSection> createState() => _ReminderSectionState();
}

class _ReminderSectionState extends ConsumerState<_ReminderSection> {
  String? _busyKey;

  DeckBoardSettings get _settings =>
      ref.watch(boardConfigProvider(widget.board.id)).valueOrNull ??
      widget.board.settings;

  Future<void> _save(String key, Object? value) async {
    if (_busyKey != null) return;
    setState(() => _busyKey = key);
    final ok = await ref
        .read(deckActionsProvider)
        .setBoardSetting(widget.board, key, value);
    if (!mounted) return;
    setState(() => _busyKey = null);
    if (ok) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final busy = _busyKey != null;
    final options = <String, String>{
      'off': context.s.notifyDueOff,
      'assigned': context.s.notifyDueAssigned,
      'all': context.s.notifyDueAll,
    };

    return DeckSection(
      title: context.s.boardReminderSection,
      description: context.s.boardReminderHint,
      children: [
        Text(context.s.notifyDueLabel,
            style: DeckText.caption(color: DeckPalette.sub)),
        const SizedBox(height: DeckSpace.xs),
        for (final entry in options.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: DeckSpace.xs),
            child: DeckListTile(
              title: entry.value,
              highlight: settings.notifyDue == entry.key,
              trailing: settings.notifyDue == entry.key
                  ? Icon(Icons.check, size: 16, color: DeckPalette.accent)
                  : null,
              onTap: busy || settings.notifyDue == entry.key
                  ? null
                  : () => _save('notify-due', entry.key),
            ),
          ),
        const SizedBox(height: DeckSpace.sm),
        DeckListTile(
          title: context.s.boardCalendarLabel,
          subtitle: context.s.boardCalendarHint,
          trailing: SizedBox(
            height: 28,
            child: Transform.scale(
              scale: 0.72,
              child: Switch(
                value: settings.calendar,
                onChanged: busy ? null : (v) => _save('calendar', v),
                activeThumbColor: DeckPalette.accent,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MemberAvatar extends StatelessWidget {
  const _MemberAvatar({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: DeckPalette.accent.withValues(alpha: 0.14),
        borderRadius: DeckRadius.smAll,
      ),
      child: Text(
        letter,
        style:
            DeckText.label(color: DeckPalette.accent, weight: FontWeight.w600),
      ),
    );
  }
}

class _PermissionSwitch extends StatelessWidget {
  const _PermissionSwitch({
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 28,
          child: Transform.scale(
            scale: 0.72,
            child: Switch(
              value: value,
              onChanged: enabled ? onChanged : null,
              activeThumbColor: DeckPalette.accent,
            ),
          ),
        ),
        const SizedBox(width: DeckSpace.xxs),
        Text(
          label,
          style: DeckText.micro(
            color: enabled ? DeckPalette.sub : DeckPalette.faint,
          ),
        ),
      ],
    );
  }
}

/// 选人对话框：输入即搜，点一条就加成成员。
Future<DeckSharee?> _showMemberSearch(BuildContext context, WidgetRef ref) {
  return showDialog<DeckSharee>(
    context: context,
    builder: (_) => const _MemberSearchDialog(),
  );
}

class _MemberSearchDialog extends ConsumerStatefulWidget {
  const _MemberSearchDialog();

  @override
  ConsumerState<_MemberSearchDialog> createState() =>
      _MemberSearchDialogState();
}

class _MemberSearchDialogState extends ConsumerState<_MemberSearchDialog> {
  final _controller = TextEditingController();
  List<DeckSharee> _results = const [];
  bool _searching = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search(String term) async {
    setState(() => _searching = true);
    final results = await ref.read(deckActionsProvider).searchSharees(term);
    if (!mounted) return;
    setState(() {
      _results = results;
      _searching = false;
    });
  }

  String _typeLabel(DeckSharee sharee) => switch (sharee.type) {
        DeckAclType.user => context.s.shareeUser,
        DeckAclType.group => context.s.shareeGroup,
        DeckAclType.circle => context.s.shareeCircle,
      };

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: DeckPalette.surface,
      title: Text(
        context.s.addMember,
        style: DeckText.label(color: DeckPalette.text, weight: FontWeight.w600),
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DeckField(
              controller: _controller,
              autofocus: true,
              hint: context.s.memberSearchHint,
              onChanged: _search,
            ),
            const SizedBox(height: DeckSpace.lg),
            if (_searching)
              const Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else if (_results.isEmpty)
              Text(context.s.memberNoResult,
                  style: DeckText.caption(color: DeckPalette.faint))
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final sharee in _results)
                      DeckSurface(
                        radius: DeckRadius.md,
                        margin: const EdgeInsets.only(bottom: DeckSpace.xs),
                        padding: const EdgeInsets.symmetric(
                            horizontal: DeckSpace.xl, vertical: DeckSpace.md),
                        onTap: () => Navigator.of(context).pop(sharee),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(sharee.label,
                                  style:
                                      DeckText.label(color: DeckPalette.text)),
                            ),
                            Text(_typeLabel(sharee),
                                style:
                                    DeckText.micro(color: DeckPalette.faint)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        DeckButton(
          label: context.s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
