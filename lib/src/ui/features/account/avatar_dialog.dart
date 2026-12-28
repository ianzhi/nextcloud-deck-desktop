// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/features/account/profile_page.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';
import 'package:flutter_nc_deck/src/ui/widgets/avatar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';

/// 换头像弹窗（设计稿 F4）。
///
/// 只做三件事：预览、从本机挑一张、上传或恢复默认。上传走服务器网页那条
/// 接口（要一次 CSRF 令牌），所以真正发出请求的是用户在弹窗里点「上传」那一刻，
/// 进页面和启动都不碰它。
Future<void> showAvatarDialog(BuildContext context) {
  return showDeckDialog<void>(
    context: context,
    builder: (context) => const _AvatarDialog(),
  );
}

/// 头像文件大小上限。Nextcloud 自己也会按 `avatar` 的图片尺寸规则裁，
/// 但大图上传慢、失败还占带宽，先在本地挡一下。
const int _avatarMaxBytes = 2 * 1024 * 1024;

class _AvatarDialog extends ConsumerStatefulWidget {
  const _AvatarDialog();

  @override
  ConsumerState<_AvatarDialog> createState() => _AvatarDialogState();
}

class _AvatarDialogState extends ConsumerState<_AvatarDialog> {
  Uint8List? _bytes;
  String _filename = 'avatar.png';
  bool _busy = false;

  Future<void> _pick() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null) return;
    if (bytes.lengthInBytes > _avatarMaxBytes) {
      if (mounted) context.toastError(context.s.avatarTooLarge);
      return;
    }
    setState(() {
      _bytes = bytes;
      _filename = file.name;
    });
  }

  Future<void> _run(Future<void> Function(DeckClient client) task,
      {required String success}) async {
    final client = ref.read(deckClientProvider);
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await task(client);
      // 头像地址不变，靠这个版本号把 `?v=` 换掉，所有头像才会重新去取。
      bumpAvatarRevision();
      unawaited(ref.read(userProfileProvider.notifier).refresh());
      if (!mounted) return;
      context.toast(success);
      Navigator.of(context).maybePop();
    } catch (error) {
      if (!mounted) return;
      context.toastError('$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(activeAccountProvider);
    final profile = ref.watch(userProfileProvider).valueOrNull;
    final picked = _bytes;

    return DeckDialog(
      title: context.s.avatarDialogTitle,
      subtitle: context.s.avatarDialogSubtitle,
      icon: Icons.account_circle_outlined,
      width: DeckDialogWidth.sm,
      onClose: () => Navigator.of(context).maybePop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 104,
              height: 104,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: DeckPalette.border, width: 2),
              ),
              child: ClipOval(
                child: picked != null
                    ? Image.memory(picked, fit: BoxFit.cover)
                    : UserAvatar(
                        account: account,
                        uid: profile?.id ?? account?.username ?? '',
                        displayName: profile?.displayName ?? account?.label,
                        size: 92,
                      ),
              ),
            ),
          ),
          const SizedBox(height: DeckSpace.xl),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              DeckButton(
                label: context.s.avatarPick,
                icon: Icons.image_outlined,
                kind: DeckButtonKind.secondary,
                dense: true,
                onTap: _busy ? null : _pick,
              ),
              const SizedBox(width: DeckSpace.sm),
              DeckButton(
                label: context.s.avatarRestore,
                icon: Icons.restart_alt,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: _busy
                    ? null
                    : () => _run(
                          (client) => client.deleteAvatar(),
                          success: context.s.avatarRestored,
                        ),
              ),
            ],
          ),
          const SizedBox(height: DeckSpace.xl),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: DeckSpace.md, vertical: DeckSpace.md),
            decoration: BoxDecoration(
              color: DeckPalette.surface,
              borderRadius: DeckRadius.mdAll,
              border: Border.all(color: DeckPalette.border),
            ),
            child: Row(
              children: [
                Icon(Icons.photo_size_select_large,
                    size: 15, color: DeckPalette.faint),
                const SizedBox(width: DeckSpace.sm),
                Expanded(
                  child: Text(
                    picked != null
                        ? '$_filename · ${formatByteSize(picked.lengthInBytes)}'
                        : context.s.avatarFormatHint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DeckText.caption(color: DeckPalette.sub),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: DeckSpace.xl),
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
                label: context.s.avatarUpload,
                dense: true,
                busy: _busy,
                onTap: picked == null
                    ? null
                    : () => _run(
                          (client) => client.uploadAvatar(
                            picked,
                            filename: _filename,
                          ),
                          success: context.s.avatarUploaded,
                        ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
