// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/pomodoro.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';

/// 底部弹出的卡片选择层：搜索本地缓存里的未完成卡片，选中即关联。
///
/// 「不关联卡片」单独一行；点遮罩或返回则保持原关联不变。
Future<void> showPomoCardPicker(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _PomoCardPickerSheet(),
  );
}

class _PomoCardPickerSheet extends ConsumerStatefulWidget {
  const _PomoCardPickerSheet();

  @override
  ConsumerState<_PomoCardPickerSheet> createState() =>
      _PomoCardPickerSheetState();
}

class _PomoCardPickerSheetState extends ConsumerState<_PomoCardPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final async = ref.watch(pomodoroCardCandidatesProvider);
    final currentId = ref.watch(
      pomodoroControllerProvider.select((st) => st.card?.cardId),
    );
    final mediaQuery = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(
          maxHeight: mediaQuery.size.height * 0.82,
        ),
        decoration: BoxDecoration(
          color: DeckPalette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: DeckPalette.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v.trim()),
                  style: TextStyle(fontSize: 14, color: DeckPalette.text),
                  decoration: InputDecoration(
                    hintText: s.pomoSearchCardHint,
                    hintStyle: TextStyle(color: DeckPalette.faint),
                    prefixIcon:
                        Icon(Icons.search, size: 18, color: DeckPalette.faint),
                    filled: true,
                    fillColor: DeckPalette.surfaceHi,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              ListTile(
                leading: Icon(Icons.block, color: DeckPalette.faint, size: 20),
                title: Text(
                  s.pomoNoLinkedCard,
                  style: TextStyle(fontSize: 13.5, color: DeckPalette.sub),
                ),
                onTap: () async {
                  await ref
                      .read(pomodoroControllerProvider.notifier)
                      .setCard(null);
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
              Divider(height: 1, color: DeckPalette.divider),
              Flexible(
                child: async.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                  error: (e, _) => Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('$e',
                        style: TextStyle(color: DeckPalette.faint)),
                  ),
                  data: (all) {
                    final q = _query.toLowerCase();
                    final list = q.isEmpty
                        ? all
                        : all
                            .where((c) =>
                                c.cardTitle.toLowerCase().contains(q) ||
                                (c.boardName ?? '').toLowerCase().contains(q))
                            .toList();
                    if (list.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          s.pomoNoCardFound,
                          style: TextStyle(color: DeckPalette.faint),
                        ),
                      );
                    }
                    return ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: list.length,
                      separatorBuilder: (_, __) =>
                          Divider(height: 1, color: DeckPalette.divider),
                      itemBuilder: (context, i) {
                        final c = list[i];
                        final selected = c.cardId == currentId;
                        return ListTile(
                          title: Text(
                            c.cardTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: DeckPalette.text,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                          subtitle: Text(
                            s.pomoCardSubtitle(
                              c.boardName ?? '',
                              c.stackName ?? '',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 11.5, color: DeckPalette.faint),
                          ),
                          trailing: selected
                              ? Icon(Icons.check_circle,
                                  size: 18, color: DeckPalette.accent)
                              : null,
                          onTap: () async {
                            await ref
                                .read(pomodoroControllerProvider.notifier)
                                .setCard(c);
                            if (context.mounted) Navigator.of(context).pop();
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
