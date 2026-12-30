// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/card_filters.dart';
import 'package:flutter_nc_deck/src/state/saved_views.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';

/// 保存的视图：板内筛选 + 看板模式的本机预设。
///
/// 桌面入口是看板头部的「视图」菜单（[SavedViewsButton]）；手机不占标题栏，
/// 视图区放在筛选底部面板顶部（[SavedViewsStrip]）。应用后条件条上的
/// 「更新 / 另存为 / 退出」由 `ActiveFilterBar` 承接。
///
/// 临时筛选的语义不变：手动改动不会自动覆盖已存视图，必须显式更新或另存。

IconData savedViewModeIcon(BoardViewMode mode) => switch (mode) {
      BoardViewMode.columns => Icons.view_column_outlined,
      BoardViewMode.due => Icons.event_note_outlined,
      BoardViewMode.timeline => Icons.timeline_outlined,
    };

String savedViewModeLabel(BuildContext context, BoardViewMode mode) {
  final s = context.s;
  return switch (mode) {
    BoardViewMode.columns => s.viewColumns,
    BoardViewMode.due => s.viewDue,
    BoardViewMode.timeline => s.viewTimeline,
  };
}

/// 把一组筛选压成菜单副标题 / 弹窗里的一行摘要，例如
/// `紧急、本周 · 本周内 · 我`。只依赖看板自身标签，成员统一归并成「其他人」，
/// 免得菜单为了一行摘要去订阅成员名单。
String savedViewSummary(
  BuildContext context,
  DeckBoard board,
  CardFilters filters,
  BoardViewMode mode, {
  String myUid = '',
}) {
  final s = context.s;
  final parts = <String>[];

  String? labelTitle(int id) {
    for (final label in board.labels) {
      if (label.id == id) return label.title;
    }
    return null;
  }

  final labelNames = [
    for (final id in filters.labels) labelTitle(id),
  ].whereType<String>().toList();
  if (labelNames.isNotEmpty) {
    final shown = labelNames.take(2).join('、');
    final more = labelNames.length - 2;
    parts.add(more > 0 ? '$shown +$more' : shown);
  }

  if (filters.due != DueFilter.any) {
    parts.add(switch (filters.due) {
      DueFilter.any => s.filterDueAny,
      DueFilter.overdue => s.filterDueOverdue,
      DueFilter.today => s.filterDueToday,
      DueFilter.thisWeek => s.filterDueThisWeek,
      DueFilter.none => s.filterDueNone,
    });
  }

  if (filters.assignees.isNotEmpty) {
    parts.add(filters.assignees.map((uid) {
      if (uid == unassignedKey) return s.filterAssigneeNone;
      if (uid == myUid) return s.filterAssigneeMe;
      return s.filterAssigneeOthers;
    }).join('、'));
  }

  if (filters.hideCompleted) parts.add(s.filterHideCompleted);
  if (filters.unreadOnly) parts.add(s.filterUnreadOnly);

  // 只有模式不同、没有筛选条件时，摘要就显示模式名。
  if (parts.isEmpty) return savedViewModeLabel(context, mode);
  return parts.join(' · ');
}

/// 当前条件是否值得存成视图：有任意筛选，或停在非默认的看板模式。
bool canSaveCurrentView(CardFilters filters, BoardViewMode mode) =>
    !filters.isEmpty || mode != BoardViewMode.columns;

// --- 应用 / 更新 / 退出 / 删除等操作编排 ---

/// 应用一个已存视图：净化失效标签 → 还原筛选与模式 → 记录激活快照。
/// 不负责关闭菜单 / 弹层，由调用方按各自容器处理。
void applySavedView(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  SavedViewDef view,
) {
  final (sanitized, dropped) = sanitizeViewFilters(view.filters, board);
  ref.read(cardFiltersProvider.notifier).state = sanitized;
  ref.read(boardViewModeProvider.notifier).state = view.mode;
  ref.read(activeSavedViewProvider.notifier).state = ActiveSavedView(
    viewId: view.id,
    boardId: board.id,
    name: view.name,
    filters: sanitized,
    mode: view.mode,
  );
  if (dropped > 0) {
    context.toast(context.s.viewInvalidLabels(dropped));
  }
}

/// 退出视图：清掉激活会话与筛选，回到全部卡片；看板模式保留。
void exitActiveView(WidgetRef ref) {
  ref.read(activeSavedViewProvider.notifier).state = null;
  ref.read(cardFiltersProvider.notifier).state = const CardFilters();
}

/// 用当前筛选 / 模式覆盖激活视图。
Future<void> updateActiveView(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
) async {
  final active = ref.read(activeSavedViewProvider);
  if (active == null) return;
  final filters = ref.read(cardFiltersProvider);
  final mode = ref.read(boardViewModeProvider);
  await ref.read(savedViewRepositoryProvider).updateContent(
        active.viewId,
        filters: filters,
        mode: mode,
      );
  ref.read(activeSavedViewProvider.notifier).state = active.copyWith(
    filters: filters,
    mode: mode,
  );
  ref.invalidate(savedViewsProvider(board.id));
  if (context.mounted) context.toastSuccess(context.s.viewUpdatedToast);
}

/// 重命名视图。
Future<void> renameSavedView(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  SavedViewDef view,
) async {
  final name = await promptText(
    context,
    title: context.s.renameView,
    initial: view.name,
    confirmLabel: context.s.save,
  );
  if (name == null || name.isEmpty || name == view.name) return;
  await ref.read(savedViewRepositoryProvider).rename(view.id, name);
  final active = ref.read(activeSavedViewProvider);
  if (active?.viewId == view.id) {
    ref.read(activeSavedViewProvider.notifier).state =
        active!.copyWith(name: name);
  }
  ref.invalidate(savedViewsProvider(board.id));
}

/// 删除视图定义；若删的是当前激活视图，保留屏幕上的条件作为临时筛选，
/// 只退出「已保存」会话，不打断正在看的结果。
Future<void> deleteSavedViewFlow(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board,
  SavedViewDef view,
) async {
  final ok = await confirm(
    context,
    title: context.s.deleteView,
    detail: context.s.deleteViewConfirm(view.name),
    danger: true,
    confirmLabel: context.s.deleteView,
  );
  if (!ok) return;
  await ref.read(savedViewRepositoryProvider).delete(view.id);
  final active = ref.read(activeSavedViewProvider);
  if (active?.viewId == view.id) {
    ref.read(activeSavedViewProvider.notifier).state = null;
  }
  ref.invalidate(savedViewsProvider(board.id));
  if (context.mounted) context.toast(context.s.viewDeletedToast);
}

/// 新建 / 另存为：命名 + 确认看板模式。成功后把新视图设为激活。
/// [asNewOf] 非空表示「另存为」（仅用于决定标题，内容仍取当前条件）。
Future<void> showSaveViewDialog(
  BuildContext context,
  WidgetRef ref,
  DeckBoard board, {
  SavedViewDef? asNewOf,
}) async {
  final s = context.s;
  final filters = ref.read(cardFiltersProvider);
  final initialMode = ref.read(boardViewModeProvider);
  final myUid = ref.read(activeAccountProvider)?.username ?? '';
  final nameController = TextEditingController();
  var mode = initialMode;
  var showError = false;

  await showDeckDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        void submit() async {
          final name = nameController.text.trim();
          if (name.isEmpty) {
            setState(() => showError = true);
            return;
          }
          final repo = ref.read(savedViewRepositoryProvider);
          final newId = await repo.create(
            boardId: board.id,
            name: name,
            filters: filters,
            mode: mode,
          );
          if (!dialogContext.mounted) return;
          Navigator.of(dialogContext).pop();
          if (newId < 0) return;
          ref.read(activeSavedViewProvider.notifier).state = ActiveSavedView(
            viewId: newId,
            boardId: board.id,
            name: name,
            filters: filters,
            mode: mode,
          );
          ref.invalidate(savedViewsProvider(board.id));
          if (context.mounted) context.toastSuccess(s.viewSavedToast);
        }

        return DeckDialog(
          title: asNewOf == null ? s.saveView : s.saveViewAs,
          width: DeckDialogWidth.sm,
          onClose: () => Navigator.of(dialogContext).pop(),
          actions: [
            DeckButton(
              label: s.cancel,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: () => Navigator.of(dialogContext).pop(),
            ),
            DeckButton(
              label: s.save,
              dense: true,
              onTap: submit,
            ),
          ],
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DeckField(
                  controller: nameController,
                  autofocus: true,
                  hint: s.viewNameHint,
                  onChanged: (_) {
                    if (showError) setState(() => showError = false);
                  },
                  onSubmitted: (_) => submit(),
                ),
                if (showError) ...[
                  const SizedBox(height: 6),
                  Text(
                    s.viewNameRequired,
                    style: TextStyle(
                      fontSize: DeckType.micro,
                      color: DeckPalette.danger,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  s.viewModeLabel,
                  style: TextStyle(
                    fontSize: DeckType.caption,
                    color: DeckPalette.sub,
                  ),
                ),
                const SizedBox(height: 6),
                DeckSegmented<BoardViewMode>(
                  values: BoardViewMode.values,
                  value: mode,
                  labelOf: (c, option) => savedViewModeLabel(c, option),
                  onChanged: (next) => setState(() => mode = next),
                  size: DeckSegSize.compact,
                  tone: DeckSegTone.accent,
                  fill: true,
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: DeckPalette.pill,
                    borderRadius: DeckRadius.smAll,
                  ),
                  child: Text(
                    savedViewSummary(
                      context,
                      board,
                      filters,
                      mode,
                      myUid: myUid,
                    ),
                    style: TextStyle(
                      fontSize: DeckType.caption,
                      color: DeckPalette.sub,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(Icons.cloud_off_outlined,
                        size: 12, color: DeckPalette.faint),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        s.savedViewLocalNote,
                        style: TextStyle(
                          fontSize: DeckType.micro,
                          color: DeckPalette.faint,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  nameController.dispose();
}

// --- 桌面头部菜单 ---

/// 看板头部的「视图」入口：已存视图列表 + 保存当前条件。
class SavedViewsButton extends ConsumerStatefulWidget {
  const SavedViewsButton({super.key, required this.board});

  final DeckBoard board;

  @override
  ConsumerState<SavedViewsButton> createState() => _SavedViewsButtonState();
}

class _SavedViewsButtonState extends ConsumerState<SavedViewsButton> {
  final MenuController _controller = MenuController();

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final viewsAsync = ref.watch(savedViewsProvider(widget.board.id));
    final active = ref.watch(activeSavedViewProvider);
    final dirty = ref.watch(savedViewDirtyProvider);
    final filters = ref.watch(cardFiltersProvider);
    final mode = ref.watch(boardViewModeProvider);
    final mine = active?.boardId == widget.board.id ? active : null;
    final canSave = canSaveCurrentView(filters, mode);

    final button = MouseRegion(
      cursor: DeckCursor.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () =>
            _controller.isOpen ? _controller.close() : _controller.open(),
        child: Container(
          height: DeckSize.iconBtn,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            color: mine != null
                ? DeckPalette.accent.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: DeckRadius.smAll,
            border: Border.all(
              color: mine != null
                  ? DeckPalette.accent.withValues(alpha: 0.42)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                mine != null ? Icons.bookmark : Icons.bookmark_border_outlined,
                size: 14,
                color: mine != null ? DeckPalette.accent : DeckPalette.sub,
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 132),
                child: Text(
                  mine?.name ?? s.savedViewsEntry,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.body,
                    fontWeight:
                        mine != null ? FontWeight.w600 : FontWeight.w400,
                    color: mine != null ? DeckPalette.text : DeckPalette.sub,
                  ),
                ),
              ),
              if (mine != null && dirty) ...[
                const SizedBox(width: 5),
                Tooltip(
                  message: s.viewModified,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: DeckPalette.warn,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 3),
              Icon(Icons.keyboard_arrow_down,
                  size: 14, color: DeckPalette.faint),
            ],
          ),
        ),
      ),
    );

    return MenuAnchor(
      controller: _controller,
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        alignment: Alignment.bottomLeft,
        backgroundColor: WidgetStatePropertyAll(DeckPalette.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        elevation: const WidgetStatePropertyAll(14),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: DeckRadius.lgAll,
            side: BorderSide(color: DeckPalette.border),
          ),
        ),
      ),
      menuChildren: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300, maxHeight: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                child: Text(
                  s.savedViewsTitle,
                  style: TextStyle(
                    fontSize: DeckType.label,
                    fontWeight: FontWeight.w700,
                    color: DeckPalette.text,
                  ),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  child: viewsAsync.when(
                    loading: () => const Padding(
                      padding: EdgeInsets.all(18),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                    error: (_, __) => Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        s.savedViewsEmpty,
                        style: TextStyle(
                          fontSize: DeckType.caption,
                          color: DeckPalette.faint,
                        ),
                      ),
                    ),
                    data: (views) {
                      if (views.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                          child: Text(
                            s.savedViewsEmpty,
                            style: TextStyle(
                              fontSize: DeckType.caption,
                              height: 1.45,
                              color: DeckPalette.faint,
                            ),
                          ),
                        );
                      }
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final view in views)
                            _DesktopViewRow(
                              board: widget.board,
                              view: view,
                              selected: mine?.viewId == view.id,
                              dirty: mine?.viewId == view.id && dirty,
                              onApply: () {
                                _controller.close();
                                applySavedView(
                                    context, ref, widget.board, view);
                              },
                              onRename: () {
                                _controller.close();
                                renameSavedView(
                                    context, ref, widget.board, view);
                              },
                              onUpdate: () {
                                _controller.close();
                                updateActiveView(context, ref, widget.board);
                              },
                              onDelete: () {
                                _controller.close();
                                deleteSavedViewFlow(
                                    context, ref, widget.board, view);
                              },
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
              Divider(height: 1, color: DeckPalette.divider),
              _SaveCurrentButton(
                enabled: canSave,
                label: s.saveCurrentView,
                onTap: () {
                  _controller.close();
                  showSaveViewDialog(context, ref, widget.board);
                },
              ),
            ],
          ),
        ),
      ],
      builder: (context, controller, child) => Semantics(
        button: true,
        label: s.savedViewsTitle,
        child: button,
      ),
    );
  }
}

class _DesktopViewRow extends ConsumerWidget {
  const _DesktopViewRow({
    required this.board,
    required this.view,
    required this.selected,
    required this.dirty,
    required this.onApply,
    required this.onRename,
    required this.onUpdate,
    required this.onDelete,
  });

  final DeckBoard board;
  final SavedViewDef view;
  final bool selected;
  final bool dirty;
  final VoidCallback onApply;
  final VoidCallback onRename;
  final VoidCallback onUpdate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final myUid = ref.watch(activeAccountProvider)?.username ?? '';
    final summary =
        savedViewSummary(context, board, view.filters, view.mode, myUid: myUid);

    return InkWell(
      onTap: onApply,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 7, 6, 7),
        color: selected
            ? DeckPalette.accent.withValues(alpha: 0.08)
            : Colors.transparent,
        child: Row(
          children: [
            Icon(
              savedViewModeIcon(view.mode),
              size: 15,
              color: selected ? DeckPalette.accent : DeckPalette.faint,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          view.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: DeckType.body,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w500,
                            color: DeckPalette.text,
                          ),
                        ),
                      ),
                      if (dirty) ...[
                        const SizedBox(width: 5),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: DeckPalette.warn,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.micro,
                      color: DeckPalette.faint,
                    ),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_horiz, size: 16, color: DeckPalette.faint),
              padding: EdgeInsets.zero,
              tooltip: '',
              onSelected: (value) {
                switch (value) {
                  case 'rename':
                    onRename();
                  case 'update':
                    onUpdate();
                  case 'delete':
                    onDelete();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'rename',
                  child: _MenuRow(
                      icon: Icons.drive_file_rename_outline,
                      label: s.renameView),
                ),
                if (selected)
                  PopupMenuItem(
                    value: 'update',
                    child: _MenuRow(
                        icon: Icons.check_circle_outline, label: s.updateView),
                  ),
                PopupMenuItem(
                  value: 'delete',
                  child: _MenuRow(
                    icon: Icons.delete_outline,
                    label: s.deleteView,
                    danger: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(
      {required this.icon, required this.label, this.danger = false});

  final IconData icon;
  final String label;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? DeckPalette.danger : DeckPalette.text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(fontSize: DeckType.caption, color: color)),
      ],
    );
  }
}

class _SaveCurrentButton extends StatelessWidget {
  const _SaveCurrentButton({
    required this.enabled,
    required this.label,
    required this.onTap,
  });

  final bool enabled;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? DeckPalette.accent : DeckPalette.faint;
    return MouseRegion(
      cursor: enabled ? DeckCursor.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              Icon(Icons.add, size: 16, color: color),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: DeckType.caption,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- 手机筛选面板顶部的视图区 ---

/// 紧凑（手机）筛选面板顶部的已存视图横滑区。应用后通过 [onApplied] 关弹层。
class SavedViewsStrip extends ConsumerWidget {
  const SavedViewsStrip({super.key, required this.board, this.onApplied});

  final DeckBoard board;
  final VoidCallback? onApplied;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final viewsAsync = ref.watch(savedViewsProvider(board.id));
    final active = ref.watch(activeSavedViewProvider);
    final dirty = ref.watch(savedViewDirtyProvider);
    final filters = ref.watch(cardFiltersProvider);
    final mode = ref.watch(boardViewModeProvider);
    final canSave = canSaveCurrentView(filters, mode);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: DeckPalette.divider)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                s.savedViewsTitle,
                style: TextStyle(
                  fontSize: DeckType.caption,
                  fontWeight: FontWeight.w700,
                  color: DeckPalette.text,
                ),
              ),
              const Spacer(),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: canSave
                    ? () => showSaveViewDialog(context, ref, board)
                    : null,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add,
                          size: 15,
                          color:
                              canSave ? DeckPalette.accent : DeckPalette.faint),
                      const SizedBox(width: 4),
                      Text(
                        s.saveView,
                        style: TextStyle(
                          fontSize: DeckType.caption,
                          fontWeight: FontWeight.w600,
                          color:
                              canSave ? DeckPalette.accent : DeckPalette.faint,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          viewsAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
            error: (_, __) => Text(
              s.savedViewsEmpty,
              style:
                  TextStyle(fontSize: DeckType.micro, color: DeckPalette.faint),
            ),
            data: (views) {
              if (views.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    s.savedViewsEmpty,
                    style: TextStyle(
                      fontSize: DeckType.micro,
                      height: 1.4,
                      color: DeckPalette.faint,
                    ),
                  ),
                );
              }
              return SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: views.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final view = views[i];
                    final selected = active?.viewId == view.id;
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        applySavedView(context, ref, board, view);
                        onApplied?.call();
                      },
                      onLongPress: () => _showMobileActions(
                        context,
                        ref,
                        board,
                        view,
                        selected: selected,
                        dirty: selected && dirty,
                      ),
                      child: Center(
                        child: Container(
                          height: 34,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: selected
                                ? DeckPalette.accent.withValues(alpha: 0.14)
                                : DeckPalette.pill,
                            borderRadius: DeckRadius.xlAll,
                            border: Border.all(
                              color: selected
                                  ? DeckPalette.accent.withValues(alpha: 0.5)
                                  : DeckPalette.border,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                savedViewModeIcon(view.mode),
                                size: 13,
                                color: selected
                                    ? DeckPalette.accent
                                    : DeckPalette.sub,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                view.name,
                                style: TextStyle(
                                  fontSize: DeckType.caption,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selected
                                      ? DeckPalette.accent
                                      : DeckPalette.text,
                                ),
                              ),
                              if (selected && dirty) ...[
                                const SizedBox(width: 5),
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: DeckPalette.warn,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _showMobileActions(
    BuildContext context,
    WidgetRef ref,
    DeckBoard board,
    SavedViewDef view, {
    required bool selected,
    required bool dirty,
  }) async {
    final s = context.s;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: DeckPalette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: DeckPalette.border,
                borderRadius: DeckRadius.xlAll,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: Text(s.renameView),
              onTap: () {
                Navigator.pop(sheetContext);
                renameSavedView(context, ref, board, view);
              },
            ),
            if (selected)
              ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: Text(s.updateView),
                onTap: () {
                  Navigator.pop(sheetContext);
                  updateActiveView(context, ref, board);
                },
              ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: DeckPalette.danger),
              title: Text(s.deleteView,
                  style: TextStyle(color: DeckPalette.danger)),
              onTap: () {
                Navigator.pop(sheetContext);
                deleteSavedViewFlow(context, ref, board, view);
              },
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}
