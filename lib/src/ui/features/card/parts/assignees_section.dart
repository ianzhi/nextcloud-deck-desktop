// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../card_detail.dart';

/// 负责人：卡片的 assignedUsers 存 uid，显示名来自看板成员列表。
class _AssigneesSection extends ConsumerWidget {
  const _AssigneesSection({required this.board, required this.card});

  final DeckBoard board;
  final DeckCard card;

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref,
    List<DeckBoardParticipant> participants,
  ) async {
    final chosen = await showDeckDialog<DeckBoardParticipant>(
      context: context,
      builder: (context) => _ParticipantPicker(participants: participants),
    );
    if (chosen == null || !context.mounted) return;
    await ref
        .read(deckActionsProvider)
        .setAssignee(board, card, chosen.uid, assigned: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(boardParticipantsProvider(board.id));
    final participants = async.valueOrNull ?? const <DeckBoardParticipant>[];
    final byUid = {for (final p in participants) p.uid: p};
    final unassigned =
        participants.where((p) => !card.assignedUsers.contains(p.uid)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.s.assigneesField,
              style: TextStyle(
                  fontSize: DeckType.caption, color: DeckPalette.faint),
            ),
            const Spacer(),
            if (unassigned.isNotEmpty)
              DeckLinkButton(
                label: '+ ${context.s.addAssignee}',
                onTap: () => _pick(context, ref, unassigned),
              ),
          ],
        ),
        const SizedBox(height: 2),
        if (async.hasError)
          Text(
            context.s.assigneesLoadFailed('${async.error}'),
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
          )
        else if (participants.isEmpty)
          Text(
            context.s.noParticipants,
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
          )
        else if (card.assignedUsers.isEmpty)
          Text(
            context.s.noAssignees,
            style:
                TextStyle(fontSize: DeckType.caption, color: DeckPalette.faint),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final uid in card.assignedUsers)
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 3, 4, 3),
                  decoration: BoxDecoration(
                    color: DeckPalette.surfaceHi,
                    borderRadius: DeckRadius.smAll,
                    border: Border.all(color: DeckPalette.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        byUid[uid]?.displayName ?? uid,
                        style: TextStyle(
                          fontSize: DeckType.caption,
                          color: DeckPalette.text,
                        ),
                      ),
                      const SizedBox(width: 2),
                      InkWell(
                        mouseCursor: DeckCursor.click,
                        onTap: () => ref
                            .read(deckActionsProvider)
                            .setAssignee(board, card, uid, assigned: false),
                        child: Tooltip(
                          message: context.s.removeAssignee(
                            byUid[uid]?.displayName ?? uid,
                          ),
                          child: Icon(Icons.close,
                              size: 12, color: DeckPalette.faint),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _ParticipantPicker extends StatelessWidget {
  const _ParticipantPicker({required this.participants});

  final List<DeckBoardParticipant> participants;

  @override
  Widget build(BuildContext context) {
    return DeckDialog(
      title: context.s.assigneesField,
      icon: Icons.person_outline,
      iconTone: DeckDialogTone.neutral,
      width: DeckDialogWidth.sm,
      flushContent: true,
      onClose: () => Navigator.of(context).pop(),
      child: Flexible(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(
              horizontal: DeckSpace.sm, vertical: DeckSpace.sm),
          children: [
            for (final p in participants)
              DeckDialogOption(
                leading: Icon(Icons.person_outline,
                    size: 16, color: DeckPalette.sub),
                label: p.displayName,
                detail: p.displayName == p.uid ? null : p.uid,
                onTap: () => Navigator.of(context).pop(p),
              ),
          ],
        ),
      ),
    );
  }
}
