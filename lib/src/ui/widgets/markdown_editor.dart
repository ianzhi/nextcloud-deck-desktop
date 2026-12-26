// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/markdown_text.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/design/tokens.dart';

/// 可复用的 Markdown 编辑器：一条工具条 + 写/预览两态，**存的是原样 Markdown 文本**。
///
/// 为什么不用富文本库：`appflowy_editor` / `fleather` 都是块模型，导出 Markdown
/// 有损，而且会顺手改掉别人的原文。这里只做「给文本加标记」的辅助工具栏，
/// 原文永远是用户的，换客户端打开也还是同一份 Markdown。
///
/// 覆盖的范围就够用：标题 H1–H3、**加粗**、*斜体*、<u>下划线</u>、待办、无序/有序
/// 列表、链接。回车会自动续上列表和待办；预览里点待办框直接勾掉（写回文本）。
///
/// 复用方式：只管一个 `TextEditingController`，外壳交给调用方——卡片描述、
/// 评论、未来任何长文本字段都能直接放。
class MarkdownEditor extends StatefulWidget {
  const MarkdownEditor({
    super.key,
    required this.controller,
    this.hint = '',
    this.minLines = 6,
    this.maxLines = 14,
    this.autofocus = false,
    this.enabled = true,
    this.onChanged,
    this.compactBreakpoint = 480,
    this.initiallyPreviewing = false,
  });

  final TextEditingController controller;
  final String hint;
  final int minLines;
  final int maxLines;
  final bool autofocus;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  /// 窄于这个宽度就换成下拉/「⋯」的紧凑工具条（卡片右栏 392 那种）。
  final double compactBreakpoint;

  /// 一进来就停在预览态（只想展示、不想让用户改的场景）。
  final bool initiallyPreviewing;

  @override
  State<MarkdownEditor> createState() => MarkdownEditorState();
}

/// 公开状态类，方便外面（比如快捷键、外部按钮）调同一些格式化动作。
class MarkdownEditorState extends State<MarkdownEditor> {
  final FocusNode _focus = FocusNode();
  late bool _preview = widget.initiallyPreviewing;

  /// 预览里第几个待办框（建勾选框时按文档顺序递增）。
  int _checkboxIndex = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant MarkdownEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _focus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final text = widget.controller.text;
    // 预览态要跟着变；写态只在回车续列表时补标记，其余交给 TextField。
    if (_preview) setState(() {});
    _continueListIfNeeded(text);
    widget.onChanged?.call(text);
  }

  // ---------------------------------------------------------------- 文本编辑

  TextEditingValue get _value => widget.controller.value;

  void _setValue(String text, TextSelection selection) {
    widget.controller.value =
        TextEditingValue(text: text, selection: selection);
  }

  /// 选中区域所在的行：[start, end] 覆盖整行。
  (int, int) _selectedLineRange(String text) {
    final sel = _value.selection;
    final from = sel.isValid ? sel.start : text.length;
    final to = sel.isValid ? sel.end : text.length;
    var start = text.lastIndexOf('\n', from == 0 ? 0 : from - 1);
    start = from == 0 ? 0 : start + 1;
    if (from == 0) start = 0;
    var end = text.indexOf('\n', to);
    if (end == -1) end = text.length;
    return (start, end);
  }

  /// 对选中的每一行做一次变换，光标按增减量挪回去。
  void _mapLines(String Function(String line, int index) transform) {
    final text = widget.controller.text;
    final (start, end) = _selectedLineRange(text);
    final block = text.substring(start, end);
    final lines = block.split('\n');
    final mapped = [
      for (var i = 0; i < lines.length; i++) transform(lines[i], i),
    ];
    final replacement = mapped.join('\n');
    final delta = replacement.length - block.length;
    final sel = _value.selection;
    _setValue(
      text.replaceRange(start, end, replacement),
      TextSelection(
        baseOffset: sel.isValid ? (sel.start + delta).clamp(0, start + replacement.length) : 0,
        extentOffset: sel.isValid
            ? (sel.end + delta).clamp(0, start + replacement.length)
            : 0,
      ),
    );
    _focus.requestFocus();
  }

  /// 给选中文字套一层标记；已经有同样的标记就脱掉（像编辑器里的开关）。
  void _wrap(String left, String right, {String? placeholder}) {
    final text = widget.controller.text;
    final sel = _value.selection;
    final from = sel.isValid ? sel.start : text.length;
    final to = sel.isValid ? sel.end : text.length;
    final selected = text.substring(from, to);

    if (selected.length >= left.length + right.length &&
        selected.startsWith(left) &&
        selected.endsWith(right)) {
      final inner =
          selected.substring(left.length, selected.length - right.length);
      _setValue(
        text.replaceRange(from, to, inner),
        TextSelection.collapsed(offset: from + inner.length),
      );
      _focus.requestFocus();
      return;
    }

    final body = selected.isEmpty ? (placeholder ?? '') : selected;
    final inserted = '$left$body$right';
    _setValue(
      text.replaceRange(from, to, inserted),
      selected.isEmpty
          ? TextSelection(
              baseOffset: from + left.length,
              extentOffset: from + left.length + body.length,
            )
          : TextSelection.collapsed(offset: from + inserted.length),
    );
    _focus.requestFocus();
  }

  void bold() => _wrap('**', '**', placeholder: context.s.mdBold);

  void italic() => _wrap('*', '*', placeholder: context.s.mdItalic);

  void underline() => _wrap('<u>', '</u>', placeholder: context.s.mdUnderline);

  /// 标题：选中行已经是这一级就去掉，否则换成这一级。
  void heading(int level) {
    final prefix = '${'#' * level} ';
    _mapLines((line, _) {
      final stripped = line.replaceFirst(RegExp(r'^\s{0,3}#{1,6}\s+'), '');
      return line.startsWith(prefix) && line == prefix + stripped
          ? stripped
          : '$prefix$stripped';
    });
  }

  /// 列表 / 待办：整块行统一加上标记；全都已经有就去掉。
  void toggleList(MarkdownListKind kind) {
    final pattern = switch (kind) {
      MarkdownListKind.todo => RegExp(r'^\s*[-*+]\s+\[[ xX]\]\s+'),
      MarkdownListKind.bullet => RegExp(r'^\s*[-*+]\s+(?!\[[ xX]\])'),
      MarkdownListKind.ordered => RegExp(r'^\s*\d+[.)]\s+'),
    };
    final text = widget.controller.text;
    final (start, end) = _selectedLineRange(text);
    final lines = text.substring(start, end).split('\n');
    final allMarked = lines
        .where((line) => line.trim().isNotEmpty)
        .every((line) => pattern.hasMatch(line));

    _mapLines((line, index) {
      final stripped = line
          .replaceFirst(RegExp(r'^\s{0,3}#{1,6}\s+'), '')
          .replaceFirst(RegExp(r'^\s*[-*+]\s+\[[ xX]\]\s+'), '')
          .replaceFirst(RegExp(r'^\s*[-*+]\s+'), '')
          .replaceFirst(RegExp(r'^\s*\d+[.)]\s+'), '');
      if (line.trim().isEmpty) return line;
      if (allMarked) return stripped;
      return switch (kind) {
        MarkdownListKind.todo => '- [ ] $stripped',
        MarkdownListKind.bullet => '- $stripped',
        MarkdownListKind.ordered => '${index + 1}. $stripped',
      };
    });
  }

  void link() {
    final text = widget.controller.text;
    final sel = _value.selection;
    final from = sel.isValid ? sel.start : text.length;
    final to = sel.isValid ? sel.end : text.length;
    final selected = text.substring(from, to);
    final label = selected.isEmpty ? context.s.mdLink : selected;
    final inserted = '[$label](https://)';
    _setValue(
      text.replaceRange(from, to, inserted),
      TextSelection(
        baseOffset: from + label.length + 3,
        extentOffset: from + label.length + 3 + 'https://'.length,
      ),
    );
    _focus.requestFocus();
  }

  /// 回车时把上一行的列表标记续到新行；空条目则把标记删掉（跟编辑器一致）。
  void _continueListIfNeeded(String text) {
    if (_preview) return;
    final sel = _value.selection;
    if (!sel.isValid || !sel.isCollapsed) return;
    final pos = sel.baseOffset;
    if (pos <= 0 || pos > text.length || text[pos - 1] != '\n') return;

    final prevLineEnd = pos - 1;
    final prevLineStart = text.lastIndexOf('\n', prevLineEnd == 0 ? 0 : prevLineEnd - 1);
    final lineStart = prevLineEnd == 0 ? 0 : prevLineStart + 1;
    final line = text.substring(lineStart, prevLineEnd);

    final todo = RegExp(r'^(\s*)([-*+])\s+\[([ xX])\]\s').firstMatch(line);
    final bullet = RegExp(r'^(\s*)([-*+])\s+').firstMatch(line);
    final ordered = RegExp(r'^(\s*)(\d+)[.)]\s+').firstMatch(line);
    final match = todo ?? bullet ?? ordered;
    if (match == null) return;

    final marker = match.group(0)!;
    final indent = match.group(1)!;
    // 只有标记没有内容：用户是想「退出列表」，把上一行的标记去掉。
    if (line.substring(marker.length).trim().isEmpty) {
      _setValue(
        text.replaceRange(lineStart, prevLineEnd, indent),
        TextSelection.collapsed(offset: lineStart + indent.length),
      );
      return;
    }

    final next = todo != null
        ? '$indent${todo.group(2)} [ ] '
        : ordered != null
            ? '$indent${int.parse(ordered.group(2)!) + 1}. '
            : '$indent${bullet!.group(2)} ';
    _setValue(
      text.replaceRange(pos, pos, next),
      TextSelection.collapsed(offset: pos + next.length),
    );
  }

  // ---------------------------------------------------------------- 视图

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyB, meta: true): bold,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): bold,
        const SingleActivator(LogicalKeyboardKey.keyI, meta: true): italic,
        const SingleActivator(LogicalKeyboardKey.keyI, control: true): italic,
        const SingleActivator(LogicalKeyboardKey.keyU, meta: true): underline,
        const SingleActivator(LogicalKeyboardKey.keyU, control: true): underline,
        for (var level = 1; level <= 3; level++)
          SingleActivator(
            LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + level - 1),
            meta: true,
            alt: true,
          ): () => heading(level),
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < widget.compactBreakpoint;
          final focused = _focus.hasFocus && !_preview;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: DeckPalette.bg,
              borderRadius: DeckRadius.mdAll,
              border: Border.all(
                color: focused
                    ? DeckPalette.accent.withValues(alpha: 0.6)
                    : DeckPalette.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildToolbar(context, compact: compact),
                const DeckHairline(),
                if (_preview)
                  _buildPreview(context)
                else
                  // TextField 需要一个 Material 祖先才能画出来；包在这里，
                  // 组件放到任何外壳里（对话框、页面、测试）都不会炸。
                  Material(
                    type: MaterialType.transparency,
                    child: _buildField(context),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildToolbar(BuildContext context, {required bool compact}) {
    final s = context.s;
    final groups = <List<Widget>>[
      [
        _ToolButton(
          tooltip: '${s.mdBold}  ⌘B',
          onTap: widget.enabled ? bold : null,
          child: const _Glyph('B', bold: true),
        ),
        _ToolButton(
          tooltip: '${s.mdItalic}  ⌘I',
          onTap: widget.enabled ? italic : null,
          child: const _Glyph('I', italic: true),
        ),
        _ToolButton(
          tooltip: '${s.mdUnderline}  ⌘U',
          onTap: widget.enabled ? underline : null,
          child: const _Glyph('U', underline: true),
        ),
      ],
      if (compact)
        [
          _MenuButton<int>(
            tooltip: s.mdHeadingMenu,
            icon: Icons.title,
            items: [
              for (var level = 1; level <= 3; level++)
                (value: level, label: s.mdHeading(level), icon: null),
            ],
            onPick: widget.enabled ? heading : null,
          ),
        ]
      else
        [
          for (var level = 1; level <= 3; level++)
            _ToolButton(
              tooltip: '${s.mdHeading(level)}  ⌥⌘$level',
              onTap: widget.enabled ? () => heading(level) : null,
              child: _Glyph('H$level', small: true),
            ),
        ],
      if (compact)
        [
          _MenuButton<MarkdownListKind>(
            tooltip: s.mdListMenu,
            icon: Icons.format_list_bulleted,
            items: [
              (value: MarkdownListKind.todo, label: s.mdTodo, icon: Icons.check_box_outlined),
              (value: MarkdownListKind.bullet, label: s.mdBullet, icon: Icons.format_list_bulleted),
              (value: MarkdownListKind.ordered, label: s.mdOrdered, icon: Icons.format_list_numbered),
            ],
            onPick: widget.enabled ? toggleList : null,
          ),
        ]
      else
        [
          _ToolButton(
            tooltip: s.mdTodo,
            onTap: widget.enabled ? () => toggleList(MarkdownListKind.todo) : null,
            child: const Icon(Icons.check_box_outlined, size: 15),
          ),
          _ToolButton(
            tooltip: s.mdBullet,
            onTap: widget.enabled ? () => toggleList(MarkdownListKind.bullet) : null,
            child: const Icon(Icons.format_list_bulleted, size: 15),
          ),
          _ToolButton(
            tooltip: s.mdOrdered,
            onTap: widget.enabled ? () => toggleList(MarkdownListKind.ordered) : null,
            child: const Icon(Icons.format_list_numbered, size: 15),
          ),
        ],
      [
        if (compact)
          _MenuButton<MarkdownExtra>(
            tooltip: s.mdMore,
            icon: Icons.more_horiz,
            items: [
              (value: MarkdownExtra.underline, label: s.mdUnderline, icon: Icons.format_underlined),
              (value: MarkdownExtra.link, label: s.mdLink, icon: Icons.link),
            ],
            onPick: widget.enabled
                ? (extra) => switch (extra) {
                      MarkdownExtra.underline => underline(),
                      MarkdownExtra.link => link(),
                    }
                : null,
          )
        else
          _ToolButton(
            tooltip: s.mdLink,
            onTap: widget.enabled ? link : null,
            child: const Icon(Icons.link, size: 15),
          ),
      ],
    ];

    return SizedBox(
      height: DeckSize.toolbar,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: DeckSpace.sm),
        child: Row(
          children: [
            for (var i = 0; i < groups.length; i++) ...[
              if (i > 0)
                Container(
                  width: 1,
                  height: 14,
                  margin: const EdgeInsets.symmetric(horizontal: DeckSpace.xs),
                  color: DeckPalette.border,
                ),
              ...groups[i],
            ],
            const Spacer(),
            _ModeSwitch(
              preview: _preview,
              onChanged: (value) {
                setState(() => _preview = value);
                if (!value) _focus.requestFocus();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildField(BuildContext context) {
    return TextField(
      controller: widget.controller,
      focusNode: _focus,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      maxLines: widget.maxLines,
      minLines: widget.minLines,
      keyboardType: TextInputType.multiline,
      style: TextStyle(
        fontSize: DeckType.body,
        height: DeckType.line,
        color: DeckPalette.text,
      ),
      cursorColor: DeckPalette.accent,
      decoration: InputDecoration(
        hintText: widget.hint,
        hintStyle: TextStyle(
          fontSize: DeckType.body,
          height: DeckType.line,
          color: DeckPalette.faint,
        ),
        border: InputBorder.none,
        isDense: true,
        contentPadding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final data = widget.controller.text;
    if (data.trim().isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Text(
          context.s.mdEmptyPreview,
          style: TextStyle(fontSize: DeckType.body, color: DeckPalette.faint),
        ),
      );
    }
    // 勾选框按文档顺序编号：builder 在建的时候会按顺序回调，所以从头数一遍。
    _checkboxIndex = 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: MarkdownBody(
        data: markdownForDisplay(data),
        selectable: true,
        styleSheet: _styleSheet(context),
        // markdown 没有「下划线」语法，但网页端/别的客户端用 `<u>` 存；
        // 这里自己认它，不然预览里会看到赤裸的标签。
        inlineSyntaxes: [_UnderlineSyntax()],
        builders: {'u': _UnderlineBuilder()},
        onTapLink: (text, href, title) => _openLink(context, href),
        checkboxBuilder: (checked) {
          final index = _checkboxIndex++;
          return _PreviewCheckbox(
            checked: checked,
            onTap: widget.enabled
                ? () {
                    final next = toggleTaskAt(widget.controller.text, index);
                    if (next != widget.controller.text) {
                      widget.controller.value = TextEditingValue(
                        text: next,
                        selection: widget.controller.selection,
                      );
                    }
                  }
                : null,
          );
        },
      ),
    );
  }

  void _openLink(BuildContext context, String? href) {
    if (href == null || href.isEmpty) return;
    final uri = Uri.tryParse(href);
    if (uri == null) return;
    // 外链交给系统浏览器；非 http(s)（相对链接、锚点）先忽略，避免打开奇怪协议。
    if (uri.scheme == 'http' || uri.scheme == 'https') {
      unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));
    }
  }

  MarkdownStyleSheet _styleSheet(BuildContext context) {
    TextStyle text(double size, {Color? color, FontWeight? weight}) => TextStyle(
          fontSize: size,
          height: DeckType.line,
          color: color ?? DeckPalette.text,
          fontWeight: weight,
        );

    // 不用 `fromTheme`：本项目用的是 material_ui 的 ThemeData，和
    // flutter_markdown_plus 认的 ThemeData 是两套类；这里把要用的样式直接给全，
    // 没给的部分它自己会补默认值。
    return MarkdownStyleSheet(
      p: text(DeckType.body),
      a: text(DeckType.body, color: DeckPalette.accent),
      strong: text(DeckType.body, weight: FontWeight.w700),
      em: text(DeckType.body).copyWith(fontStyle: FontStyle.italic),
      h1: text(DeckType.headline, weight: FontWeight.w700),
      h2: text(DeckType.title, weight: FontWeight.w700),
      h3: text(DeckType.label, weight: FontWeight.w700),
      h1Padding: const EdgeInsets.only(top: DeckSpace.lg, bottom: DeckSpace.xs),
      h2Padding: const EdgeInsets.only(top: DeckSpace.md, bottom: DeckSpace.xs),
      h3Padding: const EdgeInsets.only(top: DeckSpace.sm, bottom: DeckSpace.xxs),
      pPadding: const EdgeInsets.only(bottom: DeckSpace.sm),
      listBullet: text(DeckType.body),
      listIndent: 18,
      blockSpacing: DeckSpace.sm,
      blockquote: text(DeckType.body, color: DeckPalette.sub),
      blockquoteDecoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: DeckRadius.smAll,
        border: Border(left: BorderSide(color: DeckPalette.border, width: 2)),
      ),
      blockquotePadding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      code: TextStyle(
        fontFamily: 'Menlo',
        fontSize: DeckType.caption,
        color: DeckPalette.text,
        backgroundColor: DeckPalette.surfaceHi,
      ),
      codeblockDecoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: DeckRadius.smAll,
      ),
      codeblockPadding: const EdgeInsets.all(10),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: DeckPalette.border)),
      ),
      checkbox: text(DeckType.body, color: DeckPalette.sub),
      blockquoteAlign: WrapAlignment.start,
      listBulletPadding: const EdgeInsets.only(right: DeckSpace.sm),
    );
  }
}

/// `<u>…</u>`：markdown 标准里没有下划线，这里补一个内联语法。
class _UnderlineSyntax extends md.InlineSyntax {
  _UnderlineSyntax() : super(r'<u>(.+?)</u>');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('u', match[1]!));
    return true;
  }
}

/// 把 `<u>` 元素画成带下划线的文字。
class _UnderlineBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final base = parentStyle ?? preferredStyle;
    return Text(
      element.textContent,
      style: (base ?? const TextStyle()).copyWith(
        decoration: TextDecoration.underline,
        decorationColor: DeckPalette.sub,
      ),
    );
  }
}

/// 工具条上能做的事（紧凑模式里塞进「⋯」的两项）。
enum MarkdownExtra { underline, link }

/// 列表类型，跟工具条上的三个按钮一一对应。
enum MarkdownListKind { todo, bullet, ordered }

class _Glyph extends StatelessWidget {
  const _Glyph(
    this.label, {
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.small = false,
  });

  final String label;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool small;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: small ? 11 : 13,
        height: 1.1,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        decoration: underline ? TextDecoration.underline : null,
        decorationColor: DeckPalette.sub,
        color: DeckPalette.sub,
      ),
    );
  }
}

/// 26×26 的工具按钮：桌面 hover 亮一档，按下返回焦点给输入框。
class _ToolButton extends StatefulWidget {
  const _ToolButton({required this.tooltip, required this.onTap, required this.child});

  final String tooltip;
  final VoidCallback? onTap;
  final Widget child;

  @override
  State<_ToolButton> createState() => _ToolButtonState();
}

class _ToolButtonState extends State<_ToolButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: widget.onTap == null
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: DeckSize.toolButton,
            height: DeckSize.toolButton,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hover ? DeckPalette.surfaceHi : Colors.transparent,
              borderRadius: DeckRadius.smAll,
            ),
            child: IconTheme(
              data: IconThemeData(color: DeckPalette.sub, size: 15),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// 下拉式工具按钮（紧凑工具条里的「H」「列表」「⋯」）。
class _MenuButton<T> extends StatelessWidget {
  const _MenuButton({
    required this.tooltip,
    required this.icon,
    required this.items,
    required this.onPick,
  });

  final String tooltip;
  final IconData icon;
  final List<({T value, String label, IconData? icon})> items;
  final ValueChanged<T>? onPick;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      enabled: onPick != null,
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      color: DeckPalette.surfaceHi,
      position: PopupMenuPosition.under,
      onSelected: onPick,
      itemBuilder: (context) => [
        for (final item in items)
          PopupMenuItem<T>(
            value: item.value,
            height: 34,
            child: Row(
              children: [
                if (item.icon != null) ...[
                  Icon(item.icon, size: 14, color: DeckPalette.sub),
                  const SizedBox(width: DeckSpace.md),
                ],
                Text(
                  item.label,
                  style: TextStyle(fontSize: DeckType.body, color: DeckPalette.text),
                ),
              ],
            ),
          ),
      ],
      child: Container(
        width: DeckSize.toolButton,
        height: DeckSize.toolButton,
        alignment: Alignment.center,
        child: Icon(icon, size: 15, color: DeckPalette.sub),
      ),
    );
  }
}

/// 右侧「写 / 预览」分段开关。
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.preview, required this.onChanged});

  final bool preview;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget segment(String label, bool value) {
      final selected = preview == value;
      return GestureDetector(
        onTap: () => onChanged(value),
        child: Container(
          height: DeckSize.toolButton - 4,
          padding: const EdgeInsets.symmetric(horizontal: DeckSpace.md),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? DeckPalette.surface : Colors.transparent,
            borderRadius: DeckRadius.xsAll,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: DeckType.caption,
              color: selected ? DeckPalette.text : DeckPalette.faint,
            ),
          ),
        ),
      );
    }

    return Container(
      height: DeckSize.toolButton,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: DeckPalette.surfaceHi,
        borderRadius: DeckRadius.smAll,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          segment(context.s.mdWrite, false),
          segment(context.s.mdPreview, true),
        ],
      ),
    );
  }
}

/// 预览态的勾选框：点一下就写回文本（`- [ ]` ↔ `- [x]`）。
class _PreviewCheckbox extends StatelessWidget {
  const _PreviewCheckbox({required this.checked, required this.onTap});

  final bool checked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(right: DeckSpace.sm),
          child: Icon(
            checked ? Icons.check_box : Icons.check_box_outline_blank,
            size: 15,
            color: checked ? DeckPalette.accent : DeckPalette.sub,
          ),
        ),
      ),
    );
  }
}
