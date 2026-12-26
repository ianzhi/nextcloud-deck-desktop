// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:material_ui/material_ui.dart';

/// 附件从哪儿来。
enum AttachmentSource {
  /// 本机文件：读成字节 multipart 传上去，服务器存一份。
  device,

  /// 网盘（Nextcloud Files）里已有的文件：挂引用，不复制、不占空间。
  cloud,
}

/// 点「添加附件」后的来源选择。
///
/// 手机上一律用底部面板（离拇指近、也不用挤进小弹窗）；桌面上走统一弹窗
/// `DeckDialog`。两条路用同一份 `DeckDialogOption` 行，视觉上不会一边一个样。
/// 都在应用内完成，不再把用户丢去网页端挑文件。
Future<AttachmentSource?> showAttachmentSourcePicker(BuildContext context) {
  if (isCompactWidth(context)) {
    return showModalBottomSheet<AttachmentSource>(
      context: context,
      backgroundColor: DeckPalette.surfaceHi,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(DeckRadius.lg)),
      ),
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              DeckSpace.md, 0, DeckSpace.md, DeckSpace.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    DeckSpace.md, 0, DeckSpace.md, DeckSpace.md),
                child: Text(
                  context.s.addAttachmentTitle,
                  style: DeckText.label(
                      color: DeckPalette.text, weight: FontWeight.w600),
                ),
              ),
              ..._choices(context),
            ],
          ),
        ),
      ),
    );
  }

  return showDeckDialog<AttachmentSource>(
    context: context,
    builder: (context) => DeckDialog(
      title: context.s.addAttachmentTitle,
      icon: Icons.attach_file,
      width: DeckDialogWidth.sm,
      onClose: () => Navigator.of(context).pop(),
      flushContent: true,
      contentPadding: const EdgeInsets.fromLTRB(
          DeckSpace.sm, DeckSpace.sm, DeckSpace.sm, DeckSpace.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _choices(context),
      ),
    ),
  );
}

/// 两个来源行。图标替代勾选圈（这里不是「选一个状态」，是「走哪条路」）。
List<Widget> _choices(BuildContext context) => [
      DeckDialogOption(
        leading: Icon(Icons.upload_file, size: 16, color: DeckPalette.sub),
        label: context.s.uploadFromDevice,
        hint: context.s.uploadFromDeviceHint,
        onTap: () => Navigator.of(context).pop(AttachmentSource.device),
      ),
      DeckDialogOption(
        leading: Icon(Icons.folder_open_outlined,
            size: 16, color: DeckPalette.sub),
        label: context.s.uploadFromCloud,
        hint: context.s.uploadFromCloudHint,
        onTap: () => Navigator.of(context).pop(AttachmentSource.cloud),
      ),
    ];
