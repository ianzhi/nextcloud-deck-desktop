// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models.dart';
import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'design/tokens.dart';
import 'theme.dart';

/// 看板的筛选条：标签与负责人。
///
/// 两类条件互不影响地叠加（同一类内是「或」，跨类是「且」），筛选结果同时作用于
/// 列视图和到期视图——两处看到的卡片集合必须一致，否则切换视图会像丢数据。
/// 看板上没有任何标签、也没有成员时不占位置。
///
/// 成员名单只在点开负责人选择时才去拉：这条栏常驻在标题下面，
/// 不该为了画几个头像就多发一个请求（离线时还会拖慢首屏）。
class BoardFilterBar extends ConsumerWidget {
  const BoardFilterBar({super.key, required this.board});

  final DeckBoard board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(cardFiltersProvider);
    final names = ref.watch(personNamesProvider);
    final hasMembers = filters.assignees.isNotEmpty ||
        board.activeStacks
            .any((s) => s.activeCards.any((c) => c.assignedUsers.isNotEmpty));
    if (board.labels.isEmpty && !hasMembers) {
      return const SizedBox.shrink();
    }

    return Container(
      color: DeckPalette.surface,
      padding: const EdgeInsets.fromLTRB(12, 0, 6, 6),
      child: Row(
        children: [
          Icon(Icons.filter_alt_outlined, size: 13, color: DeckPalette.faint),
          const SizedBox(width: 6),
          Expanded(
            child: SizedBox(
              height: 26,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final label in board.labels) ...[
                    _FilterChip(
                      text: label.title,
                      color: label.uiColor,
                      selected: filters.labels.contains(label.id),
                      onTap: () => ref
                          .read(cardFiltersProvider.notifier)
                          .update((f) => f.toggleLabel(label.id)),
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (hasMembers)
                    _FilterChip(
                      text: filters.assignees.isEmpty
                          ? context.s.filterAssignees
                          : filters.assignees
                              .map((uid) => names[uid] ?? uid)
                              .join('、'),
                      color: DeckPalette.accent,
                      selected: filters.assignees.isNotEmpty,
                      icon: Icons.person_outline,
                      onTap: () => _pickAssignees(context, ref),
                    ),
                ],
              ),
            ),
          ),
          if (!filters.isEmpty)
            TextButton(
              onPressed: () => ref.read(cardFiltersProvider.notifier).state =
                  const CardFilters(),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 24),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                foregroundColor: DeckPalette.accent,
                textStyle: const TextStyle(fontSize: DeckType.micro),
              ),
              child: Text(context.s.filterClear),
            ),
        ],
      ),
    );
  }

  Future<void> _pickAssignees(BuildContext context, WidgetRef ref) async {
    var people = ref.read(boardParticipantsProvider(board.id)).valueOrNull ??
        const <DeckBoardParticipant>[];
    if (people.isEmpty) {
      try {
        people = await ref.read(boardParticipantsProvider(board.id).future);
      } catch (_) {
        people = const <DeckBoardParticipant>[];
      }
      // 名字拿到就记下来，筛选条上的「负责人」胶囊才有名字可显示。
      ref.read(personNamesProvider.notifier).state = {
        ...ref.read(personNamesProvider),
        for (final p in people)
          if (p.displayName.isNotEmpty) p.uid: p.displayName,
      };
    }
    if (people.isEmpty) {
      // 名单拿不到时退回卡片上真正出现过的负责人，至少还能筛。
      final uids = <String>{
        for (final stack in board.activeStacks)
          for (final card in stack.activeCards) ...card.assignedUsers,
      };
      people = [
        for (final uid in uids)
          DeckBoardParticipant(uid: uid, displayName: uid),
      ];
    }
    if (!context.mounted || people.isEmpty) return;

    await showDialog<void>(
      context: context,
      builder: (_) => _AssigneePicker(people: people),
    );
  }
}

class _AssigneePicker extends ConsumerWidget {
  const _AssigneePicker({required this.people});

  final List<DeckBoardParticipant> people;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(cardFiltersProvider).assignees;
    return AlertDialog(
      backgroundColor: DeckPalette.surface,
      title: Text(
        context.s.filterAssignees,
        style: TextStyle(fontSize: DeckType.title, color: DeckPalette.text),
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: 6),
      content: SizedBox(
        width: 260,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final person in people)
              CheckboxListTile(
                dense: true,
                value: current.contains(person.uid),
                title: Text(
                  person.displayName.isEmpty ? person.uid : person.displayName,
                  style: TextStyle(
                    fontSize: DeckType.body,
                    color: DeckPalette.text,
                  ),
                ),
                onChanged: (_) => ref
                    .read(cardFiltersProvider.notifier)
                    .update((f) => f.toggleAssignee(person.uid)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.s.close),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.text,
    required this.color,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String text;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: DeckCursor.click,
      onTap: onTap,
      borderRadius: DeckRadius.xsAll,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: selected ? 0.32 : 0.12),
          borderRadius: DeckRadius.xsAll,
          border: Border.all(color: selected ? color : Colors.transparent),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null)
              Icon(icon, size: 11, color: color)
            else
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            const SizedBox(width: 5),
            Text(
              text,
              style: TextStyle(
                fontSize: DeckType.micro,
                color: DeckPalette.text,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
