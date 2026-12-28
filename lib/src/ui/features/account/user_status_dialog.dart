// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/user_profile.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';

/// 状态消息弹窗（设计稿 F3 桌面 / F7 手机）。
///
/// 桌面走统一弹窗，手机走底部面板——两条路共用一份 [_StatusEditor]，
/// 只有外壳和按钮排布不同，不会一边一个样子。
Future<void> showUserStatusDialog(BuildContext context) async {
  if (isCompactWidth(context)) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: DeckPalette.surfaceHi,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(DeckRadius.lg)),
      ),
      builder: (context) => const SafeArea(
        top: false,
        child: Padding(
          padding:
              EdgeInsets.fromLTRB(DeckSpace.xl, 0, DeckSpace.xl, DeckSpace.xl),
          child: _StatusEditor(compact: true),
        ),
      ),
    );
    return;
  }

  await showDeckDialog<void>(
    context: context,
    builder: (context) => DeckDialog(
      title: context.s.userStatusTitle,
      subtitle: context.s.userStatusSubtitle,
      width: DeckDialogWidth.md,
      onClose: () => Navigator.of(context).maybePop(),
      child: const _StatusEditor(embedded: true),
    ),
  );
}

/// 状态的圆点 + 文字徽标。资料页和手机账号卡都用它，颜色和文案只有一处。
class PresencePill extends StatelessWidget {
  const PresencePill({
    super.key,
    this.presence,
    this.label,
    this.onTap,
    this.dense = false,
  });

  /// 有值就画圆点，颜色跟着档位走。
  final UserPresence? presence;

  /// 覆盖文字（状态消息那条用消息正文）；留空按 [presence] 取文案。
  final String? label;

  final VoidCallback? onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final text =
        label ?? (presence == null ? '' : presenceText(context.s, presence!));
    final body = Container(
      height: dense ? 22 : 26,
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10),
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: DeckRadius.xlAll,
        border: Border.all(color: DeckPalette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (presence != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: presenceColor(presence!),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: DeckSpace.sm),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: DeckType.caption,
                color: DeckPalette.sub,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return body;
    return MouseRegion(
      cursor: DeckCursor.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: body,
      ),
    );
  }
}

/// 档位 → 文案。
String presenceText(DeckStrings s, UserPresence presence) => switch (presence) {
      UserPresence.online => s.presenceOnline,
      UserPresence.away => s.presenceAway,
      UserPresence.dnd => s.presenceDnd,
      UserPresence.invisible => s.presenceInvisible,
      UserPresence.offline => s.presenceOffline,
    };

/// 档位 → 圆点颜色。勿扰用红、离开用黄、隐身灰、在线绿。
Color presenceColor(UserPresence presence) => switch (presence) {
      UserPresence.online => DeckPalette.ok,
      UserPresence.away => DeckPalette.warn,
      UserPresence.dnd => DeckPalette.danger,
      UserPresence.invisible => DeckPalette.faint,
      UserPresence.offline => DeckPalette.faint,
    };

String presenceHint(DeckStrings s, UserPresence presence) => switch (presence) {
      UserPresence.online => s.presenceOnlineHint,
      UserPresence.away => s.presenceAwayHint,
      UserPresence.dnd => s.presenceDndHint,
      UserPresence.invisible => s.presenceInvisibleHint,
      UserPresence.offline => s.presenceInvisibleHint,
    };

/// 状态消息保留多久。
enum _StatusKeep { forever, min30, hour1, hour4, endOfDay }

String _keepLabel(DeckStrings s, _StatusKeep keep) => switch (keep) {
      _StatusKeep.forever => s.statusKeepForever,
      _StatusKeep.min30 => s.statusKeep30m,
      _StatusKeep.hour1 => s.statusKeep1h,
      _StatusKeep.hour4 => s.statusKeep4h,
      _StatusKeep.endOfDay => s.statusKeepToday,
    };

DateTime? _keepDeadline(_StatusKeep keep) {
  final now = DateTime.now();
  return switch (keep) {
    _StatusKeep.forever => null,
    _StatusKeep.min30 => now.add(const Duration(minutes: 30)),
    _StatusKeep.hour1 => now.add(const Duration(hours: 1)),
    _StatusKeep.hour4 => now.add(const Duration(hours: 4)),
    // 「今天结束」按本地时区当天 23:59 算，服务器只认时间戳。
    _StatusKeep.endOfDay => DateTime(now.year, now.month, now.day, 23, 59, 59),
  };
}

/// 常用状态 emoji。做整套表情面板不值当，这几个够表达「在忙 / 在听 / 出门」。
const _statusEmojis = ['☕', '🎧', '💼', '🌴', '🤒', '📵'];

class _StatusEditor extends ConsumerStatefulWidget {
  const _StatusEditor({this.compact = false, this.embedded = false});

  /// 手机底部面板：按钮通栏、四档横排。
  final bool compact;

  /// 嵌在别处（设置页）时不画自己的标题。
  final bool embedded;

  @override
  ConsumerState<_StatusEditor> createState() => _StatusEditorState();
}

class _StatusEditorState extends ConsumerState<_StatusEditor> {
  late UserPresence _presence;
  late TextEditingController _message;
  String? _icon;
  _StatusKeep _keep = _StatusKeep.forever;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final current = ref.read(userStatusProvider).valueOrNull;
    _presence = current?.selectablePresence ?? UserPresence.online;
    _message = TextEditingController(text: current?.message ?? '');
    _icon = current?.icon;
    _keep = _keepFrom(current?.clearAt);
  }

  static _StatusKeep _keepFrom(DateTime? clearAt) {
    if (clearAt == null) return _StatusKeep.forever;
    final left = clearAt.difference(DateTime.now());
    if (left.inMinutes <= 45) return _StatusKeep.min30;
    if (left.inHours <= 2) return _StatusKeep.hour1;
    if (left.inHours <= 6) return _StatusKeep.hour4;
    return _StatusKeep.endOfDay;
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    final text = _message.text.trim();
    final hadMessage =
        ref.read(userStatusProvider).valueOrNull?.hasMessage ?? false;
    try {
      await ref.read(userStatusProvider.notifier).save(
            presence: _presence,
            message: text,
            icon: _icon,
            clearAt: text.isEmpty ? null : _keepDeadline(_keep),
            clearMessage: text.isEmpty && hadMessage,
          );
      if (!mounted) return;
      context.toast(context.s.statusSaved);
      Navigator.of(context).maybePop();
    } catch (error) {
      if (!mounted) return;
      context.toastError(context.s.statusSaveFailed, detail: '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _pickKeep() async {
    final picked = await showDeckChoice<_StatusKeep>(
      context: context,
      title: context.s.statusKeepLabel,
      values: _StatusKeep.values,
      value: _keep,
      labelOf: (keep) => _keepLabel(context.s, keep),
    );
    if (picked != null && mounted) setState(() => _keep = picked);
  }

  @override
  Widget build(BuildContext context) {
    final hasMessage = _message.text.trim().isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.embedded) ...[
          Text(
            context.s.userStatusTitle,
            style: DeckText.title(color: DeckPalette.text)
                .copyWith(fontWeight: FontWeight.w700, fontSize: 15),
          ),
          const SizedBox(height: DeckSpace.xs),
          Text(
            context.s.userStatusSubtitle,
            style: DeckText.caption(color: DeckPalette.sub),
          ),
          const SizedBox(height: DeckSpace.xl),
        ],
        if (widget.compact)
          Row(
            children: [
              for (final presence in UserPresenceX.selectable) ...[
                Expanded(
                    child: _CompactPresence(
                  presence: presence,
                  selected: presence == _presence,
                  onTap: () => setState(() => _presence = presence),
                )),
                if (presence != UserPresenceX.selectable.last)
                  const SizedBox(width: DeckSpace.sm),
              ],
            ],
          )
        else
          for (final presence in UserPresenceX.selectable)
            _PresenceOption(
              presence: presence,
              selected: presence == _presence,
              onTap: () => setState(() => _presence = presence),
            ),
        const SizedBox(height: DeckSpace.xl),
        Text(
          context.s.statusMessageLabel,
          style: DeckText.caption(color: DeckPalette.faint),
        ),
        const SizedBox(height: DeckSpace.sm),
        Container(
          decoration: BoxDecoration(
            color: DeckPalette.surface,
            borderRadius: DeckRadius.mdAll,
            border: Border.all(color: DeckPalette.border),
          ),
          padding: const EdgeInsets.fromLTRB(
              DeckSpace.md, DeckSpace.xs, DeckSpace.sm, DeckSpace.xs),
          child: Row(
            children: [
              if (_icon != null) ...[
                Text(_icon!, style: const TextStyle(fontSize: 15)),
                const SizedBox(width: DeckSpace.sm),
              ],
              Expanded(
                child: DeckField(
                  controller: _message,
                  hint: context.s.statusMessageHint,
                  dense: true,
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (hasMessage)
                DeckLinkButton(
                  label: context.s.statusMessageClear,
                  dense: true,
                  onTap: () => setState(() {
                    _message.clear();
                    _icon = null;
                  }),
                ),
            ],
          ),
        ),
        const SizedBox(height: DeckSpace.md),
        Wrap(
          spacing: DeckSpace.sm,
          runSpacing: DeckSpace.xs,
          children: [
            for (final emoji in _statusEmojis)
              MouseRegion(
                cursor: DeckCursor.click,
                child: GestureDetector(
                  onTap: () =>
                      setState(() => _icon = _icon == emoji ? null : emoji),
                  child: Container(
                    width: 30,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _icon == emoji
                          ? DeckPalette.accent.withValues(alpha: 0.16)
                          : DeckPalette.surface,
                      borderRadius: DeckRadius.smAll,
                      border: Border.all(
                        color: _icon == emoji
                            ? DeckPalette.accent.withValues(alpha: 0.45)
                            : DeckPalette.border,
                      ),
                    ),
                    child: Text(emoji, style: const TextStyle(fontSize: 14)),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: DeckSpace.lg),
        Text(
          context.s.statusKeepLabel,
          style: DeckText.caption(color: DeckPalette.faint),
        ),
        const SizedBox(height: DeckSpace.sm),
        InkWell(
          mouseCursor: DeckCursor.click,
          borderRadius: DeckRadius.mdAll,
          onTap: _pickKeep,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: DeckSpace.md),
            decoration: BoxDecoration(
              color: DeckPalette.surface,
              borderRadius: DeckRadius.mdAll,
              border: Border.all(color: DeckPalette.border),
            ),
            child: Row(
              children: [
                Icon(Icons.schedule, size: 15, color: DeckPalette.faint),
                const SizedBox(width: DeckSpace.sm),
                Text(
                  _keepLabel(context.s, _keep),
                  style: DeckText.body(color: DeckPalette.text),
                ),
                const Spacer(),
                Icon(Icons.chevron_right, size: 15, color: DeckPalette.faint),
              ],
            ),
          ),
        ),
        const SizedBox(height: DeckSpace.xl),
        if (widget.compact)
          DeckButton(
            label: context.s.save,
            expand: true,
            busy: _busy,
            onTap: _save,
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              DeckButton(
                label: context.s.cancel,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: DeckSpace.sm),
              DeckButton(
                label: context.s.save,
                dense: true,
                busy: _busy,
                onTap: _save,
              ),
            ],
          ),
      ],
    );
  }
}

/// 桌面弹窗里的一档：圆点 + 名称 + 说明 + 右侧选择圈。
class _PresenceOption extends StatelessWidget {
  const _PresenceOption({
    required this.presence,
    required this.selected,
    required this.onTap,
  });

  final UserPresence presence;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: DeckCursor.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(
              horizontal: DeckSpace.md, vertical: DeckSpace.sm),
          decoration: BoxDecoration(
            color: selected
                ? DeckPalette.accent.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: DeckRadius.smAll,
          ),
          child: Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: presenceColor(presence),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: DeckSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      presenceText(context.s, presence),
                      style: DeckText.label(color: DeckPalette.text),
                    ),
                    Text(
                      presenceHint(context.s, presence),
                      style: DeckText.caption(color: DeckPalette.faint),
                    ),
                  ],
                ),
              ),
              _RadioDot(selected: selected),
            ],
          ),
        ),
      ),
    );
  }
}

/// 手机四档横排的一个格子：圆点在文字上面，选中给底色。
class _CompactPresence extends StatelessWidget {
  const _CompactPresence({
    required this.presence,
    required this.selected,
    required this.onTap,
  });

  final UserPresence presence;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: DeckCursor.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: DeckSpace.lg),
          decoration: BoxDecoration(
            color: selected
                ? DeckPalette.accent.withValues(alpha: 0.12)
                : DeckPalette.surface,
            borderRadius: DeckRadius.mdAll,
            border: Border.all(
              color: selected
                  ? DeckPalette.accent.withValues(alpha: 0.45)
                  : DeckPalette.border,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: presenceColor(presence),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(height: DeckSpace.sm),
              Text(
                presenceText(context.s, presence),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: DeckType.caption,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? DeckPalette.text : DeckPalette.sub,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RadioDot extends StatelessWidget {
  const _RadioDot({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? DeckPalette.accent : Colors.transparent,
        border: Border.all(
          color: selected ? DeckPalette.accent : DeckPalette.faint,
          width: 1.5,
        ),
      ),
      child: selected
          ? Center(
              child: Container(
                width: 5,
                height: 5,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
    );
  }
}
