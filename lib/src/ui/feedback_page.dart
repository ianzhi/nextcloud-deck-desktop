// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../core/deck_client.dart';
import '../core/feedback.dart';
import '../core/feedback_channel.dart';
import '../i18n/strings_scope.dart';
import '../state/providers.dart';
import 'mobile_title_bar.dart';
import 'responsive.dart';
import 'theme.dart';
import 'design/components.dart';
import 'widgets.dart';

/// 反馈与建议：写一段话，提交时把浏览器拉到一个预填好的 GitHub issue。
///
/// 不复刻 issue 表单里的字段，只留一个正文框——用户在手机上一格一格填
/// 「复现步骤 / 期望结果」会很痛苦，写一段话反而说得清楚。
class FeedbackForm extends ConsumerStatefulWidget {
  const FeedbackForm({super.key, this.onDone});

  /// 提交后回调（对话框里用来关掉自己）。
  final VoidCallback? onDone;

  @override
  ConsumerState<FeedbackForm> createState() => _FeedbackFormState();
}

/// 反馈往哪儿送。
///
/// [server] 写进当前服务器上的 Deck 看板（自建/团队自用）；[github] 是
/// 公开 issue（给所有用户的开发者反馈）。默认服务器——用户在自己服务器上
/// 提的东西，本来也不该默认推到 GitHub。
enum FeedbackTarget { server, github }

class _FeedbackFormState extends ConsumerState<FeedbackForm> {
  final TextEditingController _text = TextEditingController();
  FeedbackTarget _target = FeedbackTarget.server;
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
            WidgetsBinding
                    .instance.platformDispatcher.platformBrightness ==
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
    if (_target == FeedbackTarget.github) return _submitToGithub(text);
    return _submitToServer(text);
  }

  Future<void> _submitToGithub(String text) async {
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

  Future<void> _submitToServer(String text) async {
    final client = ref.read(deckClientProvider);
    if (client == null) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(context.s.notConnected)));
      return;
    }
    setState(() => _busy = true);
    try {
      await DeckFeedbackChannel(client).submit(
        title: feedbackTitleOf(text),
        description: feedbackBody(
          text: text,
          locale: _localeTag,
          theme: _themeLabel,
        ),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _text.clear();
      });
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(context.s.feedbackServerSent)));
      // 让看板列表下次刷到这张新卡（新看板则直接出现在列表里）。
      ref.invalidate(boardsProvider);
      widget.onDone?.call();
    } on DeckException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(e.message)));
    }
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
    final toServer = _target == FeedbackTarget.server;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // 两条通道：自己的服务器（默认）和公开 issue，说清各自谁能看到。
        _TargetChoice(
          value: _target,
          onChanged: (target) => setState(() => _target = target),
        ),
        const SizedBox(height: 12),
        Text(
          toServer ? context.s.feedbackServerIntro : context.s.feedbackIntro,
          style: TextStyle(
              fontSize: DeckType.caption,
              color: DeckPalette.faint,
              height: 1.55),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          minLines: 5,
          maxLines: 10,
          autofocus: false,
          textInputAction: TextInputAction.newline,
          style: TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
          decoration: InputDecoration(
            hintText: context.s.feedbackHint,
            hintStyle:
                TextStyle(fontSize: DeckType.body, color: DeckPalette.faint),
            filled: true,
            fillColor: DeckPalette.surfaceHi,
            border: OutlineInputBorder(
              borderRadius: DeckRadius.mdAll,
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.all(12),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: DeckButton(
                label: toServer
                    ? context.s.feedbackSubmitToServer
                    : context.s.feedbackSubmit,
                icon: toServer ? Icons.send_outlined : Icons.open_in_new,
                expand: true,
                busy: _busy,
                onTap: canSubmit ? _submit : null,
              ),
            ),
            const SizedBox(width: 8),
            DeckButton(
              label: context.s.feedbackCopy,
              icon: Icons.copy,
              kind: DeckButtonKind.ghost,
              dense: true,
              onTap: canSubmit ? _copy : null,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                toServer
                    ? context.s.feedbackServerHint
                    : context.s.feedbackNeedsGithub,
                style: TextStyle(
                    fontSize: DeckType.micro,
                    color: DeckPalette.faint,
                    height: 1.5),
              ),
            ),
            if (!toServer) ...[
              const SizedBox(width: 8),
              DeckButton(
                label: context.s.feedbackExisting,
                kind: DeckButtonKind.ghost,
                dense: true,
                onTap: () => _open(feedbackIssuesUri()),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// 通道选择：两枚并排的按钮，选中的那枚用强调色描边。
class _TargetChoice extends StatelessWidget {
  const _TargetChoice({required this.value, required this.onChanged});

  final FeedbackTarget value;
  final ValueChanged<FeedbackTarget> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget tile(FeedbackTarget target, IconData icon, String label) {
      final selected = target == value;
      return Expanded(
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => onChanged(target),
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: selected
                    ? DeckPalette.accent.withOpacity(0.12)
                    : DeckPalette.surface,
                borderRadius: DeckRadius.mdAll,
                border: Border.all(
                  color: selected ? DeckPalette.accent : DeckPalette.border,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon,
                      size: 15,
                      color: selected ? DeckPalette.accent : DeckPalette.sub),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: DeckType.body,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                      color: selected ? DeckPalette.accent : DeckPalette.sub,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        tile(FeedbackTarget.server, Icons.dns_outlined,
            context.s.feedbackChannelServer),
        const SizedBox(width: 8),
        tile(FeedbackTarget.github, Icons.code, context.s.feedbackChannelGithub),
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
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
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
                const SizedBox(height: 10),
                FeedbackForm(
                    onDone: () => Navigator.of(dialogContext).pop()),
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
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: const [FeedbackForm()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
