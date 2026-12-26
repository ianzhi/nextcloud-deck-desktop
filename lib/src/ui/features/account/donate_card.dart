// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';

/// 赞赏卡片：一张收款码 + 一句说明 + 「保存收款码」。
///
/// 窄屏「我的 → 请我喝咖啡」和桌面右栏的赞赏面板共用这一份，尺寸、留白、
/// 文案都只有一处定义。外面是什么容器（整页还是右栏面板）由调用方决定。
class DonateCard extends StatefulWidget {
  const DonateCard({super.key, this.bare = false});

  /// 只画内容、不套外框（[DeckSurface]）。弹窗自己已经是那张卡片，
  /// 再套一层会出现大小两层描边；手机整页则用默认值，自带外框。
  final bool bare;

  @override
  State<DonateCard> createState() => _DonateCardState();
}

class _DonateCardState extends State<DonateCard> {
  bool _saving = false;

  /// 存图走系统「保存到…」：手机上是文件选择器的另存为，桌面上是原生保存面板。
  /// 用应用私有目录落盘的话，安卓上用户根本翻不到，等于没存。
  Future<void> _save() async {
    setState(() => _saving = true);
    // 先取好文案：后面要跨 await 用，别拿着 context 过异步间隙。
    final dialogTitle = context.s.donateSave;
    final savedText = context.s.donateSaved;
    try {
      final bytes = await rootBundle.load('assets/branding/donate.png');
      final path = await FilePicker.platform.saveFile(
        dialogTitle: dialogTitle,
        fileName: 'deck-donate-qr.png',
        type: FileType.image,
        bytes: bytes.buffer.asUint8List(),
      );
      if (!mounted) return;
      // 用户取消时返回 null，不是错误，什么都不用说。
      if (path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(savedText)),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.s.donateSaveFailed('$e'))),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.coffee_outlined, size: 22, color: DeckPalette.accent),
        const SizedBox(height: DeckSpace.lg),
        Text(
          context.s.donateThanks,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: DeckType.title,
            fontWeight: FontWeight.w700,
            color: DeckPalette.text,
          ),
        ),
        const SizedBox(height: DeckSpace.sm),
        Text(
          context.s.donateHint,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: DeckType.caption, color: DeckPalette.sub),
        ),
        const SizedBox(height: 18),
        // 二维码要留白才扫得动，所以外框浅底、不裁圆角。
        ClipRRect(
          borderRadius: DeckRadius.mdAll,
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.all(DeckSpace.sm),
            child: Image.asset(
              'assets/branding/donate.png',
              width: 260,
              height: 260,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ),
        const SizedBox(height: DeckSpace.xxl),
        // 按钮宽度对齐二维码那一块，视觉上成一个整体，不要一个小胶囊浮在中间。
        SizedBox(
          width: 264,
          child: PrimaryButton(
            label: _saving ? context.s.donatesaving : context.s.donateSave,
            icon: Icons.download_outlined,
            busy: _saving,
            dense: true,
            onTap: _saving ? null : _save,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          context.s.donateFooter,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: DeckType.micro, color: DeckPalette.faint),
        ),
      ],
    );
    if (widget.bare) return content;
    return DeckSurface(
      radius: DeckRadius.lg,
      padding: const EdgeInsets.symmetric(
          horizontal: DeckSpace.xxl, vertical: DeckSpace.xl),
      child: content,
    );
  }
}
