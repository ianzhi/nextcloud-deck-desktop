// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/app_feedback.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/feedback.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';

/// 把收款码存到用户选的位置。
///
/// 存图走系统「保存到…」：手机上是文件选择器的另存为，桌面上是原生保存面板。
/// 用应用私有目录落盘的话，安卓上用户根本翻不到，等于没存。
///
/// 弹窗底栏按钮、右栏/整页卡片内按钮都调这一份，落盘路径只有一处。
/// [onBusy] 把「正在存」的忙碌态交回调用方，由调用方自己管 state。
Future<void> saveDonateQr(
  BuildContext context, {
  void Function(bool busy)? onBusy,
}) async {
  onBusy?.call(true);
  // 先取好文案：后面要跨 await 用，别拿着 context 过异步间隙。
  final dialogTitle = context.s.donateSave;
  final savedText = context.s.donateSaved;
  final feedback = feedbackOf(context);
  try {
    final bytes = await rootBundle.load('assets/branding/donate.png');
    final path = await FilePicker.platform.saveFile(
      dialogTitle: dialogTitle,
      fileName: 'deck-donate-qr.png',
      type: FileType.image,
      bytes: bytes.buffer.asUint8List(),
    );
    // 用户取消时返回 null，不是错误，什么都不用说。
    if (path != null) {
      feedback.show(savedText, tone: FeedbackTone.success);
    }
  } catch (e) {
    feedback.show(
      DeckStrings.current.donateSaveFailed('$e'),
      tone: FeedbackTone.error,
    );
  } finally {
    onBusy?.call(false);
  }
}

/// 收款码本体：浅底留白，扫得动。弹窗与卡片共用这一块。
class DonateQr extends StatelessWidget {
  const DonateQr({super.key, this.size = 260});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: DeckRadius.mdAll,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(DeckSpace.sm),
        child: Image.asset(
          'assets/branding/donate.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}

/// 赞赏卡片：一张收款码 + 一句说明 + 「保存收款码」。
///
/// 窄屏「我的 → 请我喝咖啡」和桌面右栏的赞赏面板共用这一份，尺寸、留白、
/// 文案都只有一处定义。桌面弹窗走 `showDonateDialog`：标题与主按钮由统一
/// 弹窗外壳 `DeckDialog` 提供，这里只出收款码（[inDialog]）。
class DonateCard extends StatefulWidget {
  const DonateCard({super.key, this.bare = false, this.inDialog = false});

  /// 只画内容、不套外框（[DeckSurface]）。外层本身已经是那张卡片时传 true，
  /// 否则会出现大小两层描边；手机整页用默认值，自带外框。
  final bool bare;

  /// 弹窗里用：标题、说明、主按钮都由 `DeckDialog` 的头部与底栏提供，
  /// 这里只画收款码 + 一行脚注，避免一个弹窗里出现两个主按钮。
  final bool inDialog;

  @override
  State<DonateCard> createState() => _DonateCardState();
}

class _DonateCardState extends State<DonateCard> {
  bool _saving = false;

  void _setBusy(bool busy) {
    if (mounted) setState(() => _saving = busy);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.inDialog) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const DonateQr(),
          const SizedBox(height: DeckSpace.xl),
          Text(
            context.s.donateFooter,
            textAlign: TextAlign.center,
            style:
                TextStyle(fontSize: DeckType.micro, color: DeckPalette.faint),
          ),
        ],
      );
    }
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
        const DonateQr(),
        const SizedBox(height: DeckSpace.xxl),
        // 按钮宽度对齐二维码那一块，视觉上成一个整体，不要一个小胶囊浮在中间。
        SizedBox(
          width: 264,
          child: PrimaryButton(
            label: _saving ? context.s.donatesaving : context.s.donateSave,
            icon: Icons.download_outlined,
            busy: _saving,
            dense: true,
            onTap: _saving ? null : () => saveDonateQr(context, onBusy: _setBusy),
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
