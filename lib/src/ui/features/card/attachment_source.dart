// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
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
/// 手机上一律用底部面板（离拇指近、也不用挤进小弹窗）；桌面上还是居中
/// 对话框。两条路都在应用内完成，不再把用户丢去网页端挑文件。
Future<AttachmentSource?> showAttachmentSourcePicker(BuildContext context) {
  final narrow = isCompactWidth(context);
  if (narrow) {
    return showModalBottomSheet<AttachmentSource>(
      context: context,
      backgroundColor: DeckPalette.surface,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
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

  return showDialog<AttachmentSource>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: DeckPalette.surface,
      shape: RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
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
    ),
  );
}

List<Widget> _choices(BuildContext context) => [
      _SourceTile(
        icon: Icons.upload_file,
        title: context.s.uploadFromDevice,
        detail: context.s.uploadFromDeviceHint,
        onTap: () => Navigator.of(context).pop(AttachmentSource.device),
      ),
      const SizedBox(height: 6),
      _SourceTile(
        icon: Icons.folder_open_outlined,
        title: context.s.uploadFromCloud,
        detail: context.s.uploadFromCloudHint,
        onTap: () => Navigator.of(context).pop(AttachmentSource.cloud),
      ),
    ];

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      radius: DeckRadius.md,
      color: DeckPalette.surfaceHi.withValues(alpha: 0.7),
      padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, size: 18, color: DeckPalette.sub),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                      fontSize: DeckType.body, color: DeckPalette.text),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: TextStyle(
                      fontSize: DeckType.micro, color: DeckPalette.faint),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, size: 16, color: DeckPalette.faint),
        ],
      ),
    );
  }
}
