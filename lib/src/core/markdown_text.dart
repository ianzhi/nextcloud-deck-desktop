// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 纯文本层面的 Markdown 小工具：看板卡片的摘要剥离、预览里勾选待办。
///
/// 客户端仍然**原样存取** Markdown 文本（服务端就是这么存的），这里只在
/// 「不该看见语法的地方」把它抹平，不做富文本模型——那会把别的客户端的
/// 原文改写成它自己的格式。
library;

final RegExp _taskItem = RegExp(r'^(\s*)([-*+])\s+\[([ xX])\]\s?');
final RegExp _bulletItem = RegExp(r'^(\s*)[-*+]\s+');
final RegExp _orderedItem = RegExp(r'^(\s*)(\d+)[.)]\s+');
final RegExp _heading = RegExp(r'^\s{0,3}#{1,6}\s+');
final RegExp _quote = RegExp(r'^\s{0,3}>\s?');
final RegExp _image = RegExp(r'!\[([^\]]*)\]\([^)]*\)');
final RegExp _link = RegExp(r'\[([^\]]*)\]\([^)]*\)');
final RegExp _inlineCode = RegExp(r'`([^`]*)`');
final RegExp _listItemLine = RegExp(r'^\s*([-*+]|\d+[.)])\s+');
final RegExp _emphasis = RegExp(r'(\*\*\*|\*\*|\*|___|__|_|~~)');

/// 把 Markdown 抹成一行能塞进卡片的纯文字。
///
/// 卡片摘要只有两行高，`**` `- [ ]` `#` 这些符号占的就是能读的字数；
/// 图片只留它的 alt，链接只留文字，行内的强调标记直接去掉。
String markdownToPlain(String source) {
  if (source.isEmpty) return '';
  // 卡片摘要在 build 里算，看板每次滚动/悬停都会 rebuild：同一段描述被反复
  // 抹平一遍纯属白烧。按原文缓存结果（原文几乎不变），只在超限时整体清空，
  // 避免长会话里无限堆字符串。
  final cached = _plainCache[source];
  if (cached != null) return cached;
  final plain = _plainOf(source);
  if (_plainCache.length >= _plainCacheLimit) _plainCache.clear();
  _plainCache[source] = plain;
  return plain;
}

/// 最近算过的摘要：键是原文。128 条足够盖住一块看板（列 × 卡）。
final Map<String, String> _plainCache = {};
const int _plainCacheLimit = 128;

/// 抹平 Markdown 的实际实现，被 [markdownToPlain] 的缓存包了一层。
String _plainOf(String source) {
  final lines = <String>[];
  for (final raw in source.split('\n')) {
    if (raw.trim() == '---' || raw.trim() == '***') continue;
    var line = raw;
    line = line.replaceFirst(_taskItem, r'$1$2 ');
    line = line.replaceFirst(_bulletItem, r'$1• ');
    line = line.replaceFirst(_orderedItem, r'$1$2. ');
    line = line.replaceFirst(_heading, '');
    line = line.replaceFirst(_quote, '');
    lines.add(line);
  }
  var text = lines.join(' ');
  text = text.replaceAll(_image, r'$1');
  text = text.replaceAll(_link, r'$1');
  text = text.replaceAll(_inlineCode, r'$1');
  text = text.replaceAll(_emphasis, '');
  // 表格的竖线、多余空格压掉，免得摘要在中间断成一段空旷。
  text = text.replaceAll('|', ' ');
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// 预览里点第 [index] 个待办框：翻它的勾选状态，返回新文本。
///
/// [index] 按文档顺序数（0 起），和 `flutter_markdown_plus` 建勾选框的顺序一致。
/// 找不到就原样返回。
String toggleTaskAt(String source, int index) {
  var seen = -1;
  var offset = 0;
  for (final line in source.split('\n')) {
    final match = _taskItem.firstMatch(line);
    if (match != null) {
      seen++;
      if (seen == index) {
        // Match 不暴露分组偏移，自己数到 `[` 后面那个字符。
        final boxStart = offset + match.start + match.group(0)!.indexOf('[') + 1;
        final checked = match.group(3)! != ' ';
        return source.replaceRange(boxStart, boxStart + 1, checked ? ' ' : 'x');
      }
    }
    offset += line.length + 1;
  }
  return source;
}

/// 渲染用的 Markdown：把「列表项之间的空行」去掉。
///
/// 为什么要这一步：Markdown 规范里列表项之间有空行，整个列表算「松散列表」，
/// 待办框会退化成普通圆点（渲染库只在紧凑列表里画勾选框）。而用户在 Deck 里
/// 手写待办时常常隔一行再写一条。这里只影响**显示**，存储的文本原样不动。
String markdownForDisplay(String source) {
  final lines = source.split('\n');
  final kept = <String>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.trim().isEmpty &&
        kept.isNotEmpty &&
        i + 1 < lines.length &&
        _listItemLine.hasMatch(kept.last) &&
        _listItemLine.hasMatch(lines[i + 1])) {
      continue;
    }
    kept.add(line);
  }
  return kept.join('\n');
}

/// 文本里有几个待办框（预览要用它决定勾选框要不要可点）。
int countTaskItems(String source) => _taskItem.allMatches(source).length;
