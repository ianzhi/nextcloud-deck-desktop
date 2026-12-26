// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/feedback.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/util/responsive.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 反馈与建议。
///
/// 只有一条通道：把正文（附版本/平台/主题）预填进 GitHub 新建 issue。
/// 曾经还有一条「写进当前服务器的 Deck 看板」，那条路是错的——反馈落在
/// **用户自己**的 Nextcloud 上，开发者根本看不到，用户白填一遍表单。
/// 不方便上 GitHub 的人走「复制」，粘到任何他们惯用的地方。
class FeedbackForm extends ConsumerStatefulWidget {
  const FeedbackForm({super.key, this.onDone});

  /// 提交后回调（对话框里用来关掉自己）。
  final VoidCallback? onDone;

  @override
  ConsumerState<FeedbackForm> createState() => _FeedbackFormState();
}

class _FeedbackFormState extends ConsumerState<FeedbackForm> {
  final TextEditingController _text = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _localeTag {
    final language = ref.read(settingsProvider).valueOrNull?.language;
    return language == DeckLanguage.zh ? 'zh-CN' : 'en';
  }

  String get _themeLabel {
    final settings = ref.read(settingsProvider).valueOrNull;
    final dark = settings?.themeMode == DeckThemeMode.dark ||
        (settings?.themeMode == DeckThemeMode.system &&
            WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                Brightness.dark);
    final accent = (settings?.accent ?? DeckAccent.blue).id;
    return '${dark ? 'dark' : 'light'} · $accent';
  }

  Future<bool> _open(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return true;
    } catch (_) {
      // 没有浏览器 / 系统不让跳：让用户走复制这条路，别静默失败。
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(content: Text(context.s.feedbackLaunchFailed)));
      }
      return false;
    }
  }

  Future<void> _submit() async {
    final text = _text.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    final opened = await _open(feedbackIssueUri(
      text: text,
      locale: _localeTag,
      theme: _themeLabel,
    ));
    if (!mounted) return;
    setState(() => _busy = false);
    if (opened) widget.onDone?.call();
  }

  Future<void> _copy() async {
    final text = feedbackBody(
      text: _text.text,
      locale: _localeTag,
      theme: _themeLabel,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(context.s.feedbackCopied)));
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _text.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          context.s.feedbackIntro,
          style: DeckText.caption(color: DeckPalette.faint),
        ),
        const SizedBox(height: DeckSpace.xl),
        DeckField(
          controller: _text,
          hint: context.s.feedbackHint,
          minLines: 5,
          maxLines: 10,
          onTapOutside: (_) => FocusScope.of(context).unfocus(),
        ),
        const SizedBox(height: DeckSpace.xl),
        Row(
          children: [
            Expanded(
              child: DeckButton(
                label: context.s.feedbackSubmit,
                icon: Icons.open_in_new,
                expand: true,
                busy: _busy,
                onTap: canSubmit ? _submit : null,
              ),
            ),
            const SizedBox(width: DeckSpace.md),
            DeckButton(
              label: context.s.feedbackCopy,
              icon: Icons.copy,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: canSubmit ? _copy : null,
            ),
          ],
        ),
        const SizedBox(height: DeckSpace.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                context.s.feedbackNeedsGithub,
                style: DeckText.micro(color: DeckPalette.faint),
              ),
            ),
            const SizedBox(width: DeckSpace.md),
            DeckButton(
              label: context.s.feedbackExisting,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: () => _open(feedbackIssuesUri()),
            ),
          ],
        ),
      ],
    );
  }
}

/// 窄屏整页 / 宽屏居中弹窗。
Future<void> showFeedback(BuildContext context) async {
  if (!isCompactWidth(context)) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: DeckPalette.surface,
        shape: RoundedRectangleBorder(borderRadius: DeckRadius.lgAll),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
                DeckSpace.xxl, DeckSpace.xxl, DeckSpace.xxl, DeckSpace.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.s.feedbackSection,
                        style: DeckText.label(
                            color: DeckPalette.text, weight: FontWeight.w600),
                      ),
                    ),
                    IconBtn(
                      icon: Icons.close,
                      tooltip: context.s.close,
                      onTap: () => Navigator.of(dialogContext).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: DeckSpace.lg),
                FeedbackForm(onDone: () => Navigator.of(dialogContext).pop()),
              ],
            ),
          ),
        ),
      ),
    );
    return;
  }

  await Navigator.of(context).push<void>(MaterialPageRoute(
    builder: (_) => const FeedbackPage(),
  ));
}

/// 窄屏整页版：自带标题栏，和其它二级页同一个骨架。
class FeedbackPage extends StatelessWidget {
  const FeedbackPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MobileTitleBar(
            title: context.s.feedbackSection,
            leading: TitleBarAction(
              icon: Icons.arrow_back,
              tooltip: context.s.close,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(DeckSpace.xxl, DeckSpace.xl,
                    DeckSpace.xxl, DeckSpace.section),
                children: const [FeedbackForm()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
