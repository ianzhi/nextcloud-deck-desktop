// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

/// 本地日志：按天滚动一个纯文本文件，出事时能翻、能导出发给开发者。
///
/// 几条硬约束，写在这里免得以后又改回去：
/// - **绝不落盘凭据**：应用密码、Authorization 头、卡片正文、评论原文不进日志。
///   所有消息都过一遍 [redact]，网络层只记方法 + 路径 + 状态码 + 耗时。
/// - **不挡业务**：写入是内存排队 + 定时批量追加，失败就丢这一批，绝不让
///   日志把请求/界面拖住。关掉开关就立刻停写，已有文件保留。
/// - **自己管大小**：每次落盘后按「保留跨度」删过期文件，再按「存储上限」
///   从最旧的开始删，不让日志把用户磁盘吃掉。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// 日志级别。只留三档：信息、警告、错误——再多用户也分不清该看哪一档。
enum DeckLogLevel {
  info('INFO'),
  warn('WARN'),
  error('ERROR');

  const DeckLogLevel(this.tag);

  final String tag;

  /// 文件里存的字符串 → 级别，认不出来当 info。
  static DeckLogLevel parse(String raw) => switch (raw.trim()) {
        'ERROR' => DeckLogLevel.error,
        'WARN' => DeckLogLevel.warn,
        _ => DeckLogLevel.info,
      };

  int get weight => index;
}

/// 一条日志。
class DeckLogLine {
  const DeckLogLine({
    required this.at,
    required this.level,
    required this.tag,
    required this.message,
  });

  final DateTime at;
  final DeckLogLevel level;

  /// 模块名：http / sync / calendar / notify / app ……一眼看出是谁说的。
  final String tag;
  final String message;

  /// 落盘形态：`2026-12-26T20:41:03.412 INFO  sync  message`。
  ///
  /// 单行一条，换行（堆栈）压成 `⏎`：读的时候不用拼多行，坏一行也只坏一条。
  String get encoded => '${_stamp(at)} ${level.tag.padRight(5)} $tag  $message';

  static String _stamp(DateTime t) => '${t.year.toString().padLeft(4, '0')}-'
      '${t.month.toString().padLeft(2, '0')}-'
      '${t.day.toString().padLeft(2, '0')}T'
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}:'
      '${t.second.toString().padLeft(2, '0')}.'
      '${t.millisecond.toString().padLeft(3, '0')}';

  static final RegExp _line = RegExp(
    r'^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2}:\d{2}\.\d{3})\s+(\w+)\s+(\S+)\s+(.*)$',
  );

  /// 解析一行；认不出来返回 null（坏行直接跳过，不毁整份日志）。
  static DeckLogLine? decode(String raw) {
    final m = _line.firstMatch(raw);
    if (m == null) return null;
    final at = DateTime.tryParse('${m.group(1)}T${m.group(2)}');
    if (at == null) return null;
    return DeckLogLine(
      at: at,
      level: DeckLogLevel.parse(m.group(3) ?? ''),
      tag: m.group(4) ?? '',
      message: m.group(5) ?? '',
    );
  }
}

/// 日志设置：开关、保留跨度、存储上限。
class DeckLogConfig {
  const DeckLogConfig({
    this.enabled = true,
    this.retentionDays = 7,
    this.maxMegabytes = 10,
  });

  final bool enabled;

  /// 保留多少天。超出的文件在下次落盘时删掉。
  final int retentionDays;

  /// 所有日志文件加起来的上限（MB）。
  final int maxMegabytes;

  int get maxBytes => maxMegabytes * 1024 * 1024;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DeckLogConfig &&
          enabled == other.enabled &&
          retentionDays == other.retentionDays &&
          maxMegabytes == other.maxMegabytes;

  @override
  int get hashCode => Object.hash(enabled, retentionDays, maxMegabytes);
}

/// 日志目录当前的样子：给设置页和查看器底部那行用。
class DeckLogStats {
  const DeckLogStats({
    this.entries = 0,
    this.bytes = 0,
    this.files = 0,
    this.oldest,
    this.newest,
  });

  final int entries;
  final int bytes;
  final int files;
  final DateTime? oldest;
  final DateTime? newest;

  String get sizeLabel {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

/// 日志本体。全局一个实例（[instance]），core 层没有 `Ref` 也能写。
class DeckLog {
  DeckLog();

  /// 全局实例。网络拦截器、服务层都往这里写，界面读的也是它。
  static DeckLog instance = DeckLog();

  DeckLogConfig _config = const DeckLogConfig();
  Directory? _dir;

  /// 待写缓冲：行已经编码好，等「攒够条数 / 攒够字节 / 到点」再一次性 append。
  final List<String> _pending = [];
  int _pendingBytes = 0;
  Timer? _flushTimer;
  bool _flushing = false;

  /// 上次裁剪目录的时间。裁剪要遍历目录、stat 每个文件，没必要每 800ms 干一次。
  DateTime? _prunedAt;

  DeckLogConfig get config => _config;

  bool get ready => _dir != null;

  /// 绑定目录并生效设置。目录建不出来就退回「只记内存、不落盘」。
  Future<void> attach(Directory dir, DeckLogConfig config) async {
    _dir = dir;
    _config = config;
    if (!config.enabled) return;
    try {
      await dir.create(recursive: true);
    } catch (e) {
      debugPrint('日志目录创建失败：$e');
      _dir = null;
      return;
    }
    // 绑定之前攒下的那些行，立刻补写下去。
    if (_pending.isNotEmpty) unawaited(flush());
  }

  /// 设置改了立刻生效：关掉就停写（已在队列里的也丢掉，用户的意思就是别记）。
  void configure(DeckLogConfig config) {
    final wasEnabled = _config.enabled;
    _config = config;
    if (!config.enabled && wasEnabled) {
      _pending.clear();
      _pendingBytes = 0;
      _flushTimer?.cancel();
      _flushTimer = null;
    }
    if (config.enabled) _scheduleFlush();
  }

  void info(String tag, String message, {DateTime? at}) =>
      add(DeckLogLevel.info, tag, message, at: at);

  void warn(String tag, String message, {DateTime? at}) =>
      add(DeckLogLevel.warn, tag, message, at: at);

  void error(String tag, String message, {DateTime? at}) =>
      add(DeckLogLevel.error, tag, message, at: at);

  /// 记一条。开关关着就直接返回，调用方不用判断。
  ///
  /// 目录还没绑上时（启动初期）也先收着：那段日志正好是「启动出了什么事」
  /// 最需要的几行，等 `attach` 一到位就一起补写。收着是有上限的。
  void add(
    DeckLogLevel level,
    String tag,
    String message, {
    DateTime? at,
  }) {
    if (!_config.enabled) return;
    final clean = redact(message);
    final text = clean.length > 2000 ? '${clean.substring(0, 2000)}…' : clean;
    final line = DeckLogLine(
      at: at ?? DateTime.now(),
      level: level,
      tag: tag,
      message: text,
    ).encoded;
    _pending.add(line);
    _pendingBytes += line.length;
    // 还没绑目录：只收着，不排刷盘（没地方可写），超上限丢最老的。
    if (_dir == null) {
      while (_pending.length > _backlogMax) {
        _pendingBytes -= _pending.removeAt(0).length;
      }
      return;
    }
    // 条数和字节都要看：一条堆栈能顶几十条短行，只按条数攒会把单次写放大。
    if (_pending.length >= _maxLines || _pendingBytes >= _maxBytes) {
      unawaited(flush());
    } else {
      _scheduleFlush();
    }
  }

  /// 绑目录之前最多替用户记多少行（正常几百毫秒就绑上了，300 行足够）。
  static const int _backlogMax = 300;

  /// 缓冲上限：40 条或 8KB，先到先写。
  static const int _maxLines = 40;
  static const int _maxBytes = 8 * 1024;

  /// 裁剪间隔：跨天必裁，平时每 5 分钟最多一次。
  static const Duration _pruneInterval = Duration(minutes: 5);

  /// 裁剪的延迟：落盘之后隔这么久再扫目录。启动那几秒 IO 很挤，晚一点无妨。
  static const Duration _pruneDelay = Duration(seconds: 20);

  /// 攒一下再写：一屏看板刷新会连着打好几条，逐条 open/append 太浪费。
  void _scheduleFlush() {
    if (_flushTimer != null) return;
    _flushTimer = Timer(const Duration(milliseconds: 800), () {
      _flushTimer = null;
      unawaited(flush());
    });
  }

  /// 落盘 + 裁剪。写失败只丢这一批，不重试、不冒泡。
  ///
  /// [fsync] 为真才强制刷到磁盘（fsync）。平时落盘**不要**开它：一次 fsync
  /// 在这台机器上实测 300ms 级，会把 UI 线程按在地上摩擦；进程退出、切后台
  /// 这类「马上可能断电/被杀」的场合才用 [flushNow]。
  ///
  /// 裁剪**不在这条路上做**：它要列目录、删文件，赶上启动那会儿（sqlite 开库、
  /// 通知初始化都在抢 IO）能把一次「写一行」拖到 190ms、裁剪再拖 110ms。
  /// 现在只排一个延迟任务，等应用闲下来再裁。
  Future<void> flush({bool fsync = false}) async {
    if (_flushing) return;
    final dir = _dir;
    if (dir == null || !_config.enabled) return;
    _flushing = true;
    final lines = List<String>.of(_pending);
    _pending.clear();
    _pendingBytes = 0;
    try {
      if (lines.isNotEmpty) {
        final file = File('${dir.path}/${_fileName(DateTime.now())}');
        await file.writeAsString(
          '${lines.join('\n')}\n',
          mode: FileMode.append,
          flush: fsync,
        );
      }
      _schedulePrune(dir);
    } catch (e) {
      // 写失败就把这一批塞回队头（有上限），下次一起再试，不逐条重试。
      _pending.insertAll(
          0, lines.length > 200 ? lines.sublist(lines.length - 200) : lines);
      _pendingBytes = _pending.fold<int>(0, (sum, l) => sum + l.length);
      debugPrint('日志写入失败：$e');
    } finally {
      _flushing = false;
    }
  }

  Timer? _pruneTimer;

  /// 排一次延迟裁剪：到点再扫目录删过期/超额文件，别挡在当前这帧上。
  void _schedulePrune(Directory dir) {
    if (!_shouldPrune()) return;
    // 先记时间，避免每次落盘都重置这个任务（也就不会永远等不到执行）。
    _prunedAt = DateTime.now();
    if (_pruneTimer != null) return;
    _pruneTimer = Timer(_pruneDelay, () {
      _pruneTimer = null;
      final target = _dir;
      if (target == null || !_config.enabled) return;
      unawaited(_prune(target).catchError((Object e) {
        debugPrint('日志裁剪失败：$e');
      }));
    });
  }

  /// 要不要顺手裁一次目录：跨天、或离上次超过 5 分钟。
  bool _shouldPrune() {
    final last = _prunedAt;
    if (last == null) return true;
    final now = DateTime.now();
    if (now.day != last.day) return true;
    return now.difference(last) >= _pruneInterval;
  }

  /// 立刻把缓冲写下去并刷到磁盘：退出、切后台、导出前都调它。
  ///
  /// 和 [flush] 的区别有两个：把那个 800ms 的定时器提前掐掉（进程马上就要
  /// 没了，不能再等下一次触发），以及带上 fsync。
  Future<void> flushNow() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    await flush(fsync: true);
  }

  /// 读最近的日志，新的在前。
  ///
  /// [minLevel] 是「至少这一档」：看错误就只要错误，看警告就警告 + 错误。
  ///
  /// 从文件末尾**按块往前扫**，攒够 [limit] 条就停：查看器只翻最近几屏，
  /// 不该为了这 200 行把 10MB 日志整份读进内存再 split 一遍。
  Future<List<DeckLogLine>> read({
    int limit = 200,
    DeckLogLevel minLevel = DeckLogLevel.info,
    String query = '',
  }) async {
    final dir = _dir;
    if (dir == null || limit <= 0) return const [];
    final files = await _logFiles(dir);
    final needle = query.trim().toLowerCase();
    final result = <DeckLogLine>[];
    for (final file in files.reversed) {
      await _scanBackwards(file, result, limit, minLevel, needle);
      if (result.length >= limit) break;
    }
    return result;
  }

  /// 日志目录的「指纹」：每个文件的路径 + 字节数 + 修改时间。
  ///
  /// 查看器跟着最新刷新时先比一下这个，没变就整段跳过，
  /// 不用每秒重读文件、也不用重建列表。
  Future<String> signature() async {
    final dir = _dir;
    if (dir == null) return '';
    final buffer = StringBuffer();
    for (final file in await _logFiles(dir)) {
      try {
        final st = await file.stat();
        buffer.write('${file.path}:${st.size}:'
            '${st.modified.millisecondsSinceEpoch};');
      } catch (_) {
        // 单个文件读不到就跳过，指纹少一项不影响「有没有变」的判断。
      }
    }
    return buffer.toString();
  }

  /// 从文件末尾往前按块扫，命中一条就往前推一条，攒够 [limit] 停手。
  static Future<void> _scanBackwards(
    File file,
    List<DeckLogLine> out,
    int limit,
    DeckLogLevel minLevel,
    String needle,
  ) async {
    const chunk = 128 * 1024;
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      var pos = await raf.length();
      // 上一块最前面那半行：它是这块之前的行，留给下一轮拼回去。
      var pending = <int>[];
      while (pos > 0 && out.length < limit) {
        final size = pos >= chunk ? chunk : pos;
        pos -= size;
        await raf.setPosition(pos);
        final bytes = await raf.read(size);
        final text =
            utf8.decode(<int>[...bytes, ...pending], allowMalformed: true);
        final parts = text.split('\n');
        pending = utf8.encode(parts.first);
        // 块内也是新的在后：倒着遍历。
        for (var i = parts.length - 1; i >= 1 && out.length < limit; i--) {
          _accept(parts[i], out, minLevel, needle);
        }
      }
      if (pos == 0 && pending.isNotEmpty && out.length < limit) {
        _accept(
            utf8.decode(pending, allowMalformed: true), out, minLevel, needle);
      }
    } catch (_) {
      // 读不了这份（被占用、权限）就跳过，不影响其余文件。
    } finally {
      await raf?.close();
    }
  }

  static void _accept(
    String raw,
    List<DeckLogLine> out,
    DeckLogLevel minLevel,
    String needle,
  ) {
    if (raw.isEmpty) return;
    final text = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
    final line = DeckLogLine.decode(text);
    if (line == null) return;
    if (line.level.weight < minLevel.weight) return;
    if (needle.isNotEmpty && !text.toLowerCase().contains(needle)) return;
    out.add(line);
  }

  /// 导出一份纯文本（新的在前），调用方负责写到文件。
  Future<String> exportText() async {
    final lines = await read(limit: 5000);
    final head = '# $tag_header\n';
    return head + lines.map((l) => l.encoded).join('\n') + '\n';
  }

  /// 当前占用情况：条数、字节、文件数、最早/最新日期。
  ///
  /// 条数按文件做增量缓存（[_Tally]）：日志是往里追加的，
  /// 每次只数码过之后新增的那一段，不必把整份文件的每一行都解开数一遍。
  Future<DeckLogStats> stats() async {
    final dir = _dir;
    if (dir == null) return const DeckLogStats();
    var bytes = 0;
    var entries = 0;
    var files = 0;
    DateTime? oldest;
    DateTime? newest;
    for (final file in await _logFiles(dir)) {
      try {
        final st = await file.stat();
        bytes += st.size;
        files++;
        final day = _dateOf(file);
        if (day != null) {
          if (oldest == null || day.isBefore(oldest)) oldest = day;
          if (newest == null || day.isAfter(newest)) newest = day;
        }
        entries += await _countLines(file, st);
      } catch (_) {
        // 单个文件读不了就跳过，统计不因此炸掉。
      }
    }
    return DeckLogStats(
      entries: entries,
      bytes: bytes,
      files: files,
      oldest: oldest,
      newest: newest,
    );
  }

  /// 单个文件的条数缓存：字节数、换行数、修改时间。
  static final Map<String, _Tally> _tallies = {};

  /// 这份文件有多少行。没变就直接给缓存；追加过就只数新增的字节。
  static Future<int> _countLines(File file, FileStat st) async {
    final stamp = st.modified.millisecondsSinceEpoch;
    final cached = _tallies[file.path];
    final unchanged =
        cached != null && cached.bytes == st.size && cached.stamp == stamp;
    if (unchanged) return cached.lines;
    if (cached != null && st.size >= cached.bytes) {
      cached.newlines += await _countNewlines(file, cached.bytes, st.size);
      cached.bytes = st.size;
      cached.stamp = stamp;
      cached.lines = cached.newlines +
          (st.size > 0 && !await _endsWithNewline(file, st.size) ? 1 : 0);
      return cached.lines;
    }
    final fresh = _Tally()
      ..newlines = await _countNewlines(file, 0, st.size)
      ..bytes = st.size
      ..stamp = stamp;
    fresh.lines = fresh.newlines +
        (st.size > 0 && !await _endsWithNewline(file, st.size) ? 1 : 0);
    _tallies[file.path] = fresh;
    return fresh.lines;
  }

  /// 数 [start, end) 之间有多少个换行，按块读，不整份载入。
  static Future<int> _countNewlines(File file, int start, int end) async {
    if (end <= start) return 0;
    const chunk = 256 * 1024;
    RandomAccessFile? raf;
    var count = 0;
    try {
      raf = await file.open();
      await raf.setPosition(start);
      var remaining = end - start;
      while (remaining > 0) {
        final bytes = await raf.read(remaining > chunk ? chunk : remaining);
        if (bytes.isEmpty) break;
        remaining -= bytes.length;
        for (final byte in bytes) {
          if (byte == 0x0A) count++;
        }
      }
    } catch (_) {
      return count;
    } finally {
      await raf?.close();
    }
    return count;
  }

  /// 文件最后一个字节是不是换行（末尾那行没写完就不算完整一行）。
  static Future<bool> _endsWithNewline(File file, int size) async {
    if (size <= 0) return true;
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      await raf.setPosition(size - 1);
      final last = await raf.read(1);
      return last.isNotEmpty && last.first == 0x0A;
    } catch (_) {
      return true;
    } finally {
      await raf?.close();
    }
  }

  /// 手动清理：删掉全部日志文件，队列里没写的也清掉。
  Future<void> clear() async {
    _pending.clear();
    _tallies.clear();
    final dir = _dir;
    if (dir == null) return;
    for (final file in await _logFiles(dir)) {
      try {
        await file.delete();
      } catch (_) {
        // 删不掉（被占用）就算了，下次落盘还能再试。
      }
    }
  }

  /// 目录，给设置页显示位置用。
  String? get directoryPath => _dir?.path;

  // ------------------------------------------------------------- 内部

  static const String tag_header = 'flutter-nc-deck log（已脱敏：不含密码、应用密码与正文）';

  static String _fileName(DateTime day) => 'deck-'
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}.log';

  static final RegExp _fileNamePattern =
      RegExp(r'^deck-(\d{4})-(\d{2})-(\d{2})\.log$');

  Future<List<File>> _logFiles(Directory dir) async {
    final files = <File>[];
    try {
      await for (final entity in dir.list()) {
        if (entity is File) {
          final name = entity.uri.pathSegments.last;
          if (_fileNamePattern.hasMatch(name)) files.add(entity);
        }
      }
    } catch (_) {
      return const [];
    }
    files.sort((a, b) {
      final da = _dateOf(a);
      final db = _dateOf(b);
      if (da == null || db == null) return a.path.compareTo(b.path);
      return da.compareTo(db);
    });
    return files;
  }

  static DateTime? _dateOf(File file) {
    final m = _fileNamePattern.firstMatch(file.uri.pathSegments.last);
    if (m == null) return null;
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  /// 按「保留跨度」删过期文件，再按「存储上限」从最旧的删。
  ///
  /// 保留跨度按天算：今天是 12-26、留 7 天，就保留 12-20 起的文件。
  Future<void> _prune(Directory dir) async {
    var files = await _logFiles(dir);
    if (files.isEmpty) return;
    final today = DateTime.now();
    final earliest = DateTime(today.year, today.month, today.day)
        .subtract(Duration(days: _config.retentionDays - 1));
    final kept = <File>[];
    for (final file in files) {
      final day = _dateOf(file);
      if (day != null && day.isBefore(earliest)) {
        try {
          await file.delete();
          continue;
        } catch (_) {
          // 删不掉就留着，不阻塞这次落盘。
        }
      }
      kept.add(file);
    }
    files = kept;
    var total = 0;
    final sizes = <File, int>{};
    for (final file in files) {
      try {
        final size = await file.length();
        sizes[file] = size;
        total += size;
      } catch (_) {
        sizes[file] = 0;
      }
    }
    var remaining = files.length;
    for (final file in files) {
      if (total <= _config.maxBytes) break;
      // 至少留一份：全删光的话日志就永远只有刚写的几行。
      if (remaining <= 1) break;
      try {
        await file.delete();
        remaining--;
        total -= sizes[file] ?? 0;
      } catch (_) {}
    }
  }

  /// 脱敏：凭据、Bearer、Basic、应用密码出现的位置一律打码。
  ///
  /// 宁可多打一点——日志是给开发者看的，少一条细节比漏一次密码划算。
  static String redact(String input) {
    var out = input;
    // Basic / Bearer 那一长串 base64 或 token。
    out = out.replaceAllMapped(
      RegExp(r'(Basic|Bearer)\s+[A-Za-z0-9._\-+/=]{8,}'),
      (m) => '${m.group(1)} ***',
    );
    // key=value / "key": "value" 形态的敏感参数。
    out = out.replaceAllMapped(
      // Dart 的 RegExp 不认内联 `(?i)`，大小写不敏感只能靠 caseSensitive 开关。
      RegExp(
        r'(password|passwd|appPassword|token|secret|authorization|apikey|api_key)(["\s:=]+)([^\s"&,;}]{3,})',
        caseSensitive: false,
      ),
      (m) => '${m.group(1)}${m.group(2)}***',
    );
    // OCS 的密码字段有时是 URL 里的 ?password=...（同上已被覆盖），
    // 这里再兜一层：`//user:pass@host` 形态的 userinfo。
    out = out.replaceAllMapped(
      RegExp(r'//[^/\s:@]+:[^/\s@]+@'),
      (m) => '//***:***@',
    );
    return out.replaceAll('\n', ' ⏎ ');
  }
}

/// 单个日志文件的行数缓存，追加时增量更新。
class _Tally {
  int bytes = 0;
  int newlines = 0;
  int lines = 0;
  int stamp = 0;
}

/// 把任意对象描述成一行：异常带类型 + 文案，其它直接 toString。
String logDescribe(Object? error, [StackTrace? stack]) {
  final buffer = StringBuffer(error ?? 'unknown');
  if (stack != null) {
    final first = stack.toString().split('\n').take(4).join(' ← ');
    buffer.write(' ← $first');
  }
  return buffer.toString();
}

/// 只在调试时写日志的便捷包装，避免到处 `if (kDebugMode)`。
void logDebug(String tag, String message) {
  if (kDebugMode) DeckLog.instance.info(tag, message);
}

/// 把日志文本按行解析（查看器/导出共用的容错入口）。
List<DeckLogLine> parseLogLines(String text) {
  final result = <DeckLogLine>[];
  for (final raw in const LineSplitter().convert(text)) {
    final line = DeckLogLine.decode(raw);
    if (line != null) result.add(line);
  }
  return result;
}
