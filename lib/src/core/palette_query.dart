// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 命令面板的查询模型：自由全文词 + 结构化前缀条件。
///
/// 解析是纯函数，不碰数据库，方便单测。SQL 拼装在 `LocalStore` 里，
/// 因为要依赖具体表名和日期边界。
library;

/// `due:` 前缀支持的相对到期口径。
enum PaletteDue { overdue, today, tomorrow, week, none }

/// 归档过滤：默认排除归档；`is:archived` 只看归档；`is:all` 连归档一起。
enum PaletteArchived { exclude, include, only }

class PaletteQuery {
  const PaletteQuery({
    this.terms = const [],
    this.board,
    this.stack,
    this.labels = const [],
    this.due,
    this.done,
    this.archived = PaletteArchived.exclude,
  });

  /// 没有任何有效条件：面板处于空输入态（显示最近 + 新建）。
  bool get isEmpty =>
      terms.isEmpty &&
      board == null &&
      stack == null &&
      labels.isEmpty &&
      due == null &&
      done == null &&
      archived == PaletteArchived.exclude;

  /// 自由全文词（已去掉前缀语法）。多个词之间是「且」。
  final List<String> terms;

  /// `board:` / `b:` / `看板:` 的名称片段（按标题模糊匹配，也接受纯数字 id）。
  final String? board;

  /// `stack:` / `s:` / `列:` 的名称片段。
  final String? stack;

  /// `label:` / `tag:` / `l:` / `标签:` 的值；同组多个标签是「或」。
  final List<String> labels;

  final PaletteDue? due;

  /// `is:done` → true，`is:open`/`is:undone` → false；不过滤为 null。
  final bool? done;

  final PaletteArchived archived;

  PaletteQuery copyWith({
    List<String>? terms,
    String? board,
    String? stack,
    List<String>? labels,
    PaletteDue? due,
    bool? done,
    PaletteArchived? archived,
  }) {
    return PaletteQuery(
      terms: terms ?? this.terms,
      board: board ?? this.board,
      stack: stack ?? this.stack,
      labels: labels ?? this.labels,
      due: due ?? this.due,
      done: done ?? this.done,
      archived: archived ?? this.archived,
    );
  }
}

/// 命令面板「最近打开」的一条记录。
///
/// 只存展示快照 + 跳转 id：标题可能随后被改，点击时仍按 id 重新定位；
/// 卡片已删除导致定位失败时，由界面把这条最近记录清掉。
class RecentEntry {
  const RecentEntry({
    required this.kind,
    required this.id,
    required this.title,
    this.subtitle = '',
    this.parentId,
  });

  /// `card` / `board` / `action`（页面命令）。
  final String kind;
  final String id;
  final String title;
  final String subtitle;

  /// 卡片所属看板 id：最近记录只存了卡片 id，跳转时还要先切到对应看板。
  /// 看板 / 命令类型为 null。
  final String? parentId;

  String get dedupeKey => '$kind:$id';

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'id': id,
        'title': title,
        'subtitle': subtitle,
        if (parentId != null) 'parentId': parentId,
      };

  factory RecentEntry.fromJson(Map<String, dynamic> json) => RecentEntry(
        kind: json['kind'] as String? ?? 'action',
        id: '${json['id'] ?? ''}',
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        parentId: json['parentId'] == null ? null : '${json['parentId']}',
      );
}

/// 把输入拆成 token，保留引号内的空格（`label:"紧急 bug"` 是一个值）。
List<String> _splitTokens(String input) {
  final tokens = <String>[];
  final buf = StringBuffer();
  String? quote; // 当前所处的引号字符；null 表示不在引号内

  void flush() {
    final t = buf.toString();
    if (t.isNotEmpty) tokens.add(t);
    buf.clear();
  }

  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (quote != null) {
      if (ch == quote) {
        quote = null;
      } else {
        buf.write(ch);
      }
      continue;
    }
    if (ch == '"' || ch == '“' || ch == '”') {
      quote = '"';
      continue;
    }
    if (ch.trim().isEmpty) {
      flush();
    } else {
      buf.write(ch);
    }
  }
  flush();
  return tokens;
}

const _boardKeys = {'board', 'b', '看板', '板'};
const _stackKeys = {'stack', 's', '列', 'stacktitle'};
const _labelKeys = {'label', 'labels', 'tag', 'tags', 'l', '标签'};
const _dueKeys = {'due', '到期', '截止'};
const _isKeys = {'is', '状态'};

PaletteDue? parseDueValue(String raw) {
  final v = raw.trim().toLowerCase();
  switch (v) {
    case 'overdue':
    case '逾期':
    case '过期':
      return PaletteDue.overdue;
    case 'today':
    case '今天':
    case '今日':
      return PaletteDue.today;
    case 'tomorrow':
    case '明天':
      return PaletteDue.tomorrow;
    case 'week':
    case 'thisweek':
    case '本周':
    case '这周':
      return PaletteDue.week;
    case 'none':
    case 'nodate':
    case '无':
    case '无到期':
    case '未设置':
      return PaletteDue.none;
    default:
      return null;
  }
}

/// 解析命令面板输入。无法识别的 `key:value` 不报错：整段退回为自由词，
/// 避免用户输入含冒号的标题时被吞掉。
PaletteQuery parsePaletteQuery(String input) {
  final terms = <String>[];
  String? board;
  String? stack;
  final labels = <String>[];
  PaletteDue? due;
  bool? done;
  var archived = PaletteArchived.exclude;

  for (final token in _splitTokens(input)) {
    // 同时兼容英文 `:` 和中文全角 `：`。
    final sepIndex = token.indexOf(RegExp(r'[:：]'));
    if (sepIndex <= 0) {
      terms.add(token);
      continue;
    }

    final key = token.substring(0, sepIndex).trim().toLowerCase();
    final value = token.substring(sepIndex + 1).trim();
    if (value.isEmpty) {
      // `label:` 后面还没输入值：当作未完成语法，不产生过滤，也不当全文词。
      continue;
    }

    if (_boardKeys.contains(key)) {
      board = value;
    } else if (_stackKeys.contains(key)) {
      stack = value;
    } else if (_labelKeys.contains(key)) {
      labels.add(value);
    } else if (_dueKeys.contains(key)) {
      final parsed = parseDueValue(value);
      if (parsed != null) due = parsed;
    } else if (_isKeys.contains(key)) {
      switch (value.toLowerCase()) {
        case 'done':
        case 'completed':
        case '完成':
        case '已完成':
          done = true;
          break;
        case 'open':
        case 'undone':
        case 'todo':
        case '未完成':
        case '进行中':
          done = false;
          break;
        case 'archived':
        case 'archive':
        case '归档':
        case '已归档':
          archived = PaletteArchived.only;
          break;
        case 'all':
        case '全部':
          archived = PaletteArchived.include;
          break;
        default:
          terms.add(token); // 不认识的 is: 值，退回全文。
      }
    } else {
      terms.add(token); // 不认识的前缀，整段当普通词。
    }
  }

  return PaletteQuery(
    terms: terms,
    board: board,
    stack: stack,
    labels: labels,
    due: due,
    done: done,
    archived: archived,
  );
}

bool _isCjkRune(int r) =>
    (r >= 0x4E00 && r <= 0x9FFF) || // CJK 统一表意文字
    (r >= 0x3400 && r <= 0x4DBF) || // 扩展 A
    (r >= 0xF900 && r <= 0xFAFF); // 兼容表意文字

bool _isAsciiWordRune(int r) =>
    (r >= 0x30 && r <= 0x39) || // 数字
    (r >= 0x41 && r <= 0x5A) || // 大写
    (r >= 0x61 && r <= 0x7A); // 小写

/// 把一段文本切成 FTS 索引 token：
/// - 连续中文按二元组（bigram）切，解决 `unicode61` 把整句中文当一个 token；
/// - 英文/数字连续段小写保留为一个词（查询时加前缀通配）；
/// - 其他字符当分隔符。
///
/// 单字中文段保留单字，但这种 token 与二元索引未必匹配，因此查询侧
/// [termCanUseFts] 会在出现短中文词时整体退回 LIKE。
List<String> tokenizeForFts(String text) {
  final tokens = <String>[];
  final latin = StringBuffer();
  final cjk = StringBuffer();

  void flushLatin() {
    if (latin.isNotEmpty) {
      tokens.add(latin.toString().toLowerCase());
      latin.clear();
    }
  }

  void flushCjk() {
    final seg = cjk.toString();
    if (seg.isEmpty) return;
    if (seg.length == 1) {
      tokens.add(seg);
    } else {
      for (var i = 0; i < seg.length - 1; i++) {
        tokens.add(seg.substring(i, i + 2));
      }
    }
    cjk.clear();
  }

  for (final rune in text.runes) {
    if (_isCjkRune(rune)) {
      flushLatin();
      cjk.writeCharCode(rune);
    } else if (_isAsciiWordRune(rune)) {
      flushCjk();
      latin.writeCharCode(rune);
    } else {
      flushLatin();
      flushCjk();
    }
  }
  flushLatin();
  flushCjk();
  return tokens;
}

/// 一个自由词能否安全地走 bigram FTS：
/// 中文连续段至少两个字（单字在二元索引里没有对应 token），或含拉丁词。
bool termCanUseFts(String term) {
  var hasUsable = false;
  final cjk = StringBuffer();

  bool segmentOk(String seg) {
    if (seg.length >= 2) return true;
    // 单字中文段：不可用。
    return false;
  }

  for (final rune in term.runes) {
    if (_isCjkRune(rune)) {
      cjk.writeCharCode(rune);
    } else {
      if (cjk.isNotEmpty) {
        if (!segmentOk(cjk.toString())) return false;
        hasUsable = true;
        cjk.clear();
      }
      if (_isAsciiWordRune(rune)) hasUsable = true;
    }
  }
  if (cjk.isNotEmpty) {
    if (!segmentOk(cjk.toString())) return false;
    hasUsable = true;
  }
  return hasUsable;
}

/// 把自由词列表构造成 FTS5 MATCH 表达式（token 间全部 AND）。
/// 调用前应先用 [termCanUseFts] 判断；返回 null 表示无法构造，调用方走 LIKE。
String? buildFtsMatchExpression(List<String> terms) {
  final groups = <String>[];
  for (final term in terms) {
    if (!termCanUseFts(term)) return null;
    final tokens = tokenizeForFts(term);
    if (tokens.isEmpty) return null;
    final hasLatin = term.runes.any(_isAsciiWordRune);
    if (!hasLatin && tokens.length > 1) {
      // 纯中文多字词：bigram 按相邻短语匹配（"同步 步重 重试"），
      // 避免几个二元组在长文里不相邻共现也被 AND 命中。
      groups.add('("${tokens.join(' ')}")');
    } else {
      final quoted = tokens.map((t) {
        final isAscii = t.codeUnits.every((r) => _isAsciiWordRune(r));
        // 双引号包裹防 FTS 操作符注入；拉丁词加前缀通配以支持 "syn"→"sync"。
        return isAscii ? '"$t"*' : '"$t"';
      }).join(' AND ');
      groups.add('($quoted)');
    }
  }
  if (groups.isEmpty) return null;
  return groups.join(' AND ');
}

/// 转义 LIKE 通配符，配合 `ESCAPE '\'` 使用。
String escapeLike(String value) => value
    .replaceAll('\\', r'\\')
    .replaceAll('%', r'\%')
    .replaceAll('_', r'\_');
