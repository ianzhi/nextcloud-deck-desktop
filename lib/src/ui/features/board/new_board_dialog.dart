// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/models.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 新建看板：侧栏「+」打开这个弹窗，名称 / 颜色 / 到期提醒 / 日历一次设完。
///
/// 创建分两步走：`POST /boards` 只收名称和颜色，到期提醒（`notify-due`）与
/// `calendar` 是板级 config，只能对已存在的看板写。所以先建、拿到 id 再补两项；
/// 补配置失败时看板已经建好，只弹一条提示，不回滚。
Future<int?> showNewBoardDialog(BuildContext context) {
  return showDeckDialog<int>(
    context: context,
    builder: (_) => const _NewBoardDialog(),
  );
}

class _NewBoardDialog extends ConsumerStatefulWidget {
  const _NewBoardDialog();

  @override
  ConsumerState<_NewBoardDialog> createState() => _NewBoardDialogState();
}

class _NewBoardDialogState extends ConsumerState<_NewBoardDialog> {
  final _controller = TextEditingController();
  String _color = deckBoardColors.first;
  String _notifyDue = 'assigned';
  bool _calendar = false;
  bool _busy = false;

  bool get _canSubmit => _controller.text.trim().isNotEmpty && !_busy;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _controller.text.trim();
    if (title.isEmpty || _busy) return;
    setState(() => _busy = true);
    final actions = ref.read(deckActionsProvider);
    final id = await actions.createBoard(title, color: _color.toUpperCase());
    if (!mounted) return;
    if (id == null) {
      setState(() => _busy = false);
      return; // 失败原因由 deck_actions 的横幅统一报，这里只把按钮放开。
    }
    // 板级设置：建完立刻补上，省得用户再进一次看板设置。
    if (_notifyDue != 'off' || _calendar) {
      // setBoardSetting 只用到 id，这里不必等 boards 列表刷新出新板。
      final board = DeckBoard(id: id, title: title);
      if (_notifyDue != 'off') {
        await actions.setBoardSetting(board, 'notify-due', _notifyDue);
      }
      if (_calendar) {
        await actions.setBoardSetting(board, 'calendar', true);
      }
    }
    if (!mounted) return;
    Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return DeckDialog(
      title: s.newBoard,
      subtitle: s.newBoardDialogHint,
      icon: Icons.add,
      width: DeckDialogWidth.md,
      maxHeightFactor: 0.9,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Label(text: s.boardNameLabel),
          DeckField(
            controller: _controller,
            autofocus: true,
            hint: s.boardNameFieldHint,
            dense: true,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 5),
          Text(
            s.boardNameHint,
            style: TextStyle(fontSize: 10.5, color: DeckPalette.faint),
          ),
          const SizedBox(height: 14),
          _Label(text: s.boardColorLabel),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              for (final hex in deckBoardColors)
                _ColorDot(
                  hex: hex,
                  selected: hex == _color,
                  onTap: () => setState(() => _color = hex),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            s.boardColorHint,
            style: TextStyle(fontSize: 10.5, color: DeckPalette.faint),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: DeckHairline(color: null),
          ),
          _Label(text: s.notifyDueLabel),
          _Segmented(
            values: const ['off', 'assigned', 'all'],
            value: _notifyDue,
            labelOf: (v) => switch (v) {
              'off' => s.notifyDueOff,
              'assigned' => s.notifyDueAssigned,
              _ => s.notifyDueAll,
            },
            onChanged: (v) => setState(() => _notifyDue = v),
          ),
          const SizedBox(height: 5),
          Text(
            s.notifyDueHint,
            style: TextStyle(fontSize: 10.5, color: DeckPalette.faint),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Icon(Icons.calendar_month_outlined,
                    size: 14, color: DeckPalette.faint),
                const SizedBox(width: DeckSpace.md),
                Text(s.boardCalendarLabel,
                    style: TextStyle(
                        fontSize: DeckType.body, color: DeckPalette.text)),
                const SizedBox(width: DeckSpace.md),
                Expanded(
                  child: Text(
                    s.boardCalendarHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(fontSize: 10.5, color: DeckPalette.faint),
                  ),
                ),
                SizedBox(
                  height: 26,
                  child: Transform.scale(
                    scale: 0.7,
                    child: Switch(
                      value: _calendar,
                      onChanged: (v) => setState(() => _calendar = v),
                      activeThumbColor: DeckPalette.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      note: s.boardCreateNote,
      actions: [
        DeckButton(
          label: s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: _busy ? null : () => Navigator.of(context).pop(),
        ),
        DeckButton(
          label: s.createBoardAction,
          kind: DeckButtonKind.primary,
          dense: true,
          busy: _busy,
          onTap: _canSubmit ? _submit : null,
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: DeckPalette.faint,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

/// 一个颜色圆点：选中时外面多一圈描边 + 中间一个勾。
class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.hex,
    required this.selected,
    required this.onTap,
  });

  final String hex;
  final bool selected;
  final VoidCallback onTap;

  Color get _color {
    final value = int.tryParse(hex, radix: 16);
    return value == null ? DeckPalette.accent : Color(0xFF000000 | value);
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: DeckCursor.click,
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _color,
            shape: BoxShape.circle,
            border: selected
                ? Border.all(color: DeckPalette.text, width: 2)
                : null,
          ),
          child: selected
              ? Icon(
                  Icons.check,
                  size: 13,
                  color: DeckPalette.isDark ? Colors.black54 : Colors.white,
                )
              : null,
        ),
      ),
    );
  }
}

/// 三档分段选择：一格一个选项，选中填底色。
class _Segmented extends StatelessWidget {
  const _Segmented({
    required this.values,
    required this.value,
    required this.labelOf,
    required this.onChanged,
  });

  final List<String> values;
  final String value;
  final String Function(String value) labelOf;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: DeckPalette.bg,
        borderRadius: DeckRadius.mdAll,
        border: Border.all(color: DeckPalette.border),
      ),
      child: Row(
        children: [
          for (final v in values)
            Expanded(
              child: InkWell(
                mouseCursor: DeckCursor.click,
                borderRadius: DeckRadius.smAll,
                onTap: v == value ? null : () => onChanged(v),
                child: Container(
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: v == value ? DeckPalette.surfaceHi : null,
                    borderRadius: DeckRadius.smAll,
                  ),
                  child: Text(
                    labelOf(v),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight:
                          v == value ? FontWeight.w600 : FontWeight.w400,
                      color: v == value
                          ? DeckPalette.text
                          : DeckPalette.sub,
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
