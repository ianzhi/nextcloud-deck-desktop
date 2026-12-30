// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/avatar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// 本地空间的标识色板（不带 `#` 的 hex）。第一支是本地紫，和服务器看板蓝区分。
const List<String> localSpaceColors = [
  '5B5BD6',
  '2F6FEB',
  '2FA97C',
  'E08A2E',
  'D65B8A',
  '2FA3B8',
];

const String _fallbackSpaceColor = '5B5BD6';

/// 解析本地空间标识色；缺省/脏值回落本地紫。
Color localSpaceColorOf(DeckAccount account) {
  final hex = (account.color ?? _fallbackSpaceColor).replaceAll('#', '');
  final value = int.tryParse(hex, radix: 16);
  return Color(0xFF000000 | (value ?? 0x5B5BD6));
}

/// 账号头像：服务器账号用真实/首字母头像，本地空间用标识色圆角块 + 本机图标。
class AccountOrSpaceAvatar extends StatelessWidget {
  const AccountOrSpaceAvatar({
    super.key,
    required this.account,
    required this.size,
  });

  final DeckAccount account;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (!account.isLocal) {
      return AccountAvatar(account: account, size: size);
    }
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: localSpaceColorOf(account),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(
        Icons.smartphone_outlined,
        size: size * 0.58,
        color: Colors.white,
      ),
    );
  }
}

/// 新建一个纯本地空间。创建成功返回 true，取消返回 null/false。
///
/// 账号切换、进入看板外壳都由 [AccountActions.createLocalSpace] 内部的
/// `_afterAccountChanged` 完成，调用方拿到结果后一般不需要再改路由。
Future<bool?> showCreateLocalSpaceDialog(BuildContext context) {
  return showDeckDialog<bool>(
    context: context,
    builder: (_) => const _LocalSpaceDialog(),
  );
}

class _LocalSpaceDialog extends ConsumerStatefulWidget {
  const _LocalSpaceDialog();

  @override
  ConsumerState<_LocalSpaceDialog> createState() => _LocalSpaceDialogState();
}

class _LocalSpaceDialogState extends ConsumerState<_LocalSpaceDialog> {
  final _controller = TextEditingController();
  String _color = localSpaceColors.first;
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
    final name = _controller.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    await ref
        .read(accountActionsProvider)
        .createLocalSpace(name: name, color: _color);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return DeckDialog(
      title: s.createLocalSpace,
      icon: Icons.smartphone_outlined,
      width: DeckDialogWidth.sm,
      actions: [
        DeckButton(
          label: s.cancel,
          kind: DeckButtonKind.ghost,
          dense: true,
          onTap: _busy ? null : () => Navigator.of(context).pop(false),
        ),
        DeckButton(
          label: s.createLocalSpace,
          kind: DeckButtonKind.primary,
          dense: true,
          busy: _busy,
          onTap: _canSubmit ? _submit : null,
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: DeckPalette.accent.withValues(alpha: 0.07),
              borderRadius: DeckRadius.mdAll,
              border: Border.all(color: DeckPalette.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 15, color: DeckPalette.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.localSpaceCreateIntro,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.55,
                      color: DeckPalette.sub,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Label(text: s.localSpaceNameLabel),
          DeckField(
            controller: _controller,
            autofocus: true,
            hint: s.localSpaceNameHint,
            dense: true,
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 14),
          _Label(text: s.boardColorLabel),
          Wrap(
            spacing: 9,
            runSpacing: 9,
            children: [
              for (final hex in localSpaceColors)
                _ColorDot(
                  hex: hex,
                  selected: hex == _color,
                  onTap: () => setState(() => _color = hex),
                ),
            ],
          ),
        ],
      ),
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
