// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/dialogs.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';

/// 级别筛选：三档，单选。
enum _LevelFilter {
  all,
  warn,
  error;

  DeckLogLevel get minLevel => switch (this) {
        _LevelFilter.all => DeckLogLevel.info,
        _LevelFilter.warn => DeckLogLevel.warn,
        _LevelFilter.error => DeckLogLevel.error,
      };
}

/// 日志查看器（设计稿 10 帧）。
///
/// 只做三件事：按级别筛、搜关键字、跟着最新滚。整份日志按行读，
/// 首屏 [pageSize] 条，滚到底再往前翻——不把几 MB 文本一次塞进内存。
class LogsPage extends ConsumerWidget {
  const LogsPage({super.key, this.embedded = false, this.onBack});

  /// 桌面端：右栏内嵌，不自己套 Scaffold，页头带一条返回。
  final bool embedded;

  /// 内嵌时的返回动作（回设置页）。
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (embedded) return _LogsBody(onBack: onBack);
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: SafeArea(
        bottom: false,
        child: _LogsBody(
          onBack: () => Navigator.of(context).maybePop(),
          mobileBar: true,
        ),
      ),
    );
  }
}

class _LogsBody extends ConsumerStatefulWidget {
  const _LogsBody({this.onBack, this.mobileBar = false});

  final VoidCallback? onBack;
  final bool mobileBar;

  @override
  ConsumerState<_LogsBody> createState() => _LogsBodyState();
}

class _LogsBodyState extends ConsumerState<_LogsBody> {
  static const int pageSize = 200;
  static const Duration followInterval = Duration(seconds: 3);

  final TextEditingController _search = TextEditingController();
  _LevelFilter _filter = _LevelFilter.all;
  bool _follow = true;
  bool _busy = false;
  Timer? _ticker;

  List<DeckLogLine> _lines = const [];
  int _limit = pageSize;
  /// 上次读到的日志目录指纹：跟随刷新时先比它，没变就不重读、不重建列表。
  String _signature = '';
  DeckLogStats _stats = const DeckLogStats();
  int _days = 7;
  int _megabytes = 10;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _search.dispose();
    super.dispose();
  }

  String get _query => _search.text.trim();

  /// [silent] 是「跟随最新」自动刷的那次：不显示进度圈，
  /// 没变化时连 setState 都不做，免得列表每 3 秒重建一遍。
  Future<void> _reload({bool silent = false}) async {
    final service = ref.read(logServiceProvider);
    if (!silent) setState(() => _busy = true);
    // 读日志和算统计互不依赖，并起来做，别串着等。
    final (lines, stats, signature) = await (
      service.read(
        limit: _limit,
        minLevel: _filter.minLevel,
        query: _query,
      ),
      service.stats(),
      service.signature(),
    ).wait;
    if (!mounted) return;
    setState(() {
      _lines = lines;
      _stats = stats;
      _signature = signature;
      _busy = false;
    });
  }

  /// 跟随刷新：先比指纹，没新东西就什么也不做。
  Future<void> _followRefresh() async {
    if (_limit > pageSize) return;
    final signature = await ref.read(logServiceProvider).signature();
    if (!mounted || signature == _signature) return;
    await _reload(silent: true);
  }

  /// 「跟随最新」就是把列表每隔几秒重读一次；关掉就什么也不做。
  void _syncTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (!_follow) return;
    _ticker = Timer.periodic(followInterval, (_) {
      if (!mounted) return;
      // 正在翻旧日志时不跟着跳，免得用户手里那一屏被冲掉。
      if (_limit > pageSize) return;
      _followRefresh();
    });
  }

  Future<void> _export() async {
    final service = ref.read(logServiceProvider);
    final path = await service.export();
    if (!mounted) return;
    if (path == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(context.s.logExportFailed)),
      );
      return;
    }
    await Clipboard.setData(ClipboardData(text: path));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(context.s.logExported(path))),
    );
  }

  Future<void> _clear() async {
    final ok = await confirm(
      context,
      title: context.s.logClearTitle,
      detail: context.s.logClearConfirm,
      danger: true,
      confirmLabel: context.s.logClearAction,
    );
    if (!ok || !mounted) return;
    await ref.read(logServiceProvider).clear();
    if (!mounted) return;
    ref.read(logRevisionProvider.notifier).state++;
    setState(() => _limit = pageSize);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    _days = settings?.logRetentionDays ?? 7;
    _megabytes = settings?.logMaxMegabytes ?? 10;
    if (_ticker == null && _follow) _syncTicker();

    final subtitle = context.s.logViewerSubtitle(_days, _stats.entries);
    final actions = <Widget>[
      IconBtn(
        icon: Icons.refresh,
        tooltip: context.s.refresh,
        onTap: _reload,
      ),
      IconBtn(
        icon: Icons.download_outlined,
        tooltip: context.s.logExportTooltip,
        onTap: _export,
      ),
      IconBtn(
        icon: Icons.delete_outline,
        tooltip: context.s.logClearTooltip,
        color: DeckPalette.danger,
        onTap: _clear,
      ),
    ];

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.mobileBar)
          MobileTitleBar(
            title: context.s.logViewerTitle,
            subtitle: subtitle,
            leading: TitleBarAction(
              icon: Icons.arrow_back,
              tooltip: context.s.back,
              onTap: widget.onBack ?? () {},
            ),
            actions: [
              for (final action in actions)
                if (action is IconBtn)
                  TitleBarAction(
                    icon: action.icon,
                    tooltip: action.tooltip,
                    color: action.color,
                    onTap: action.onTap ?? () {},
                  ),
            ],
          )
        else
          DeckPaneHeader(
            title: context.s.logViewerTitle,
            subtitle: subtitle,
            onBack: widget.onBack,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final action in actions)
                  Padding(
                    padding: const EdgeInsets.only(left: DeckSpace.xs),
                    child: action,
                  ),
              ],
            ),
          ),
        _Tools(
          filter: _filter,
          follow: _follow,
          controller: _search,
          onFilter: (value) {
            setState(() {
              _filter = value;
              _limit = pageSize;
            });
            _reload();
          },
          onFollow: (value) {
            setState(() => _follow = value);
            _syncTicker();
          },
          onSearch: (_) {
            setState(() => _limit = pageSize);
            _reload();
          },
        ),
        Expanded(child: _buildList()),
        Padding(
          padding: const EdgeInsets.only(top: DeckSpace.md),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.s.logFooter(_days, _megabytes, _stats.sizeLabel),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.micro,
                    color: DeckPalette.faint,
                  ),
                ),
              ),
              if (_busy)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.6),
                ),
            ],
          ),
        ),
      ],
    );

    if (widget.mobileBar) return body;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          DeckSpace.xxl, DeckSpace.xl, DeckSpace.xxl, DeckSpace.xl),
      child: body,
    );
  }

  Widget _buildList() {
    if (_lines.isEmpty) {
      return EmptyHint(
        icon: Icons.receipt_long_outlined,
        title: context.s.logEmpty,
        detail: context.s.logEmptyDetail,
      );
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: DeckPalette.surface,
        borderRadius: DeckRadius.mdAll,
        border: Border.all(color: DeckPalette.border),
      ),
      // 整份列表一个 SelectionArea：跨行拖选可以一次复制，
      // 比每行一个 SelectableText 轻得多（后者每行都要自己一套手势与状态）。
      child: SelectionArea(
        child: ListView.builder(
          padding: EdgeInsets.zero,
          addAutomaticKeepAlives: false,
          itemCount: _lines.length + 1,
          itemBuilder: (context, index) {
            if (index == _lines.length) {
              // 底部那一行：还有更早的就给个按钮，没有就明说已经到了最早。
              final hasMore = _lines.length >= _limit;
              if (!hasMore) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: DeckSpace.lg),
                  child: Center(
                    child: Text(
                      context.s.logEarliest,
                      style: TextStyle(
                        fontSize: DeckType.micro,
                        color: DeckPalette.faint,
                      ),
                    ),
                  ),
                );
              }
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: DeckSpace.md),
                child: Center(
                  child: DeckLinkButton(
                    label: context.s.logLoadMore,
                    onTap: () {
                      _limit += pageSize;
                      _reload();
                    },
                  ),
                ),
              );
            }
            return _LogRowView(line: _lines[index]);
          },
        ),
      ),
    );
  }
}

class _Tools extends StatelessWidget {
  const _Tools({
    required this.filter,
    required this.follow,
    required this.controller,
    required this.onFilter,
    required this.onFollow,
    required this.onSearch,
  });

  final _LevelFilter filter;
  final bool follow;
  final TextEditingController controller;
  final ValueChanged<_LevelFilter> onFilter;
  final ValueChanged<bool> onFollow;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: DeckSpace.md),
      child: Row(
        children: [
          DeckSegmented<_LevelFilter>(
            values: _LevelFilter.values,
            value: filter,
            size: DeckSegSize.compact,
            labelOf: (context, value) => switch (value) {
              _LevelFilter.all => context.s.logFilterAll,
              _LevelFilter.warn => context.s.logFilterWarn,
              _LevelFilter.error => context.s.logFilterError,
            },
            onChanged: onFilter,
          ),
          const SizedBox(width: DeckSpace.lg),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: DeckField(
                controller: controller,
                hint: context.s.logSearchHint,
                onSubmitted: onSearch,
                dense: true,
              ),
            ),
          ),
          const Spacer(),
          DeckSegmented<bool>(
            values: const [true, false],
            value: follow,
            size: DeckSegSize.compact,
            labelOf: (context, value) =>
                value ? context.s.logFollow : context.s.logFollowOff,
            onChanged: onFollow,
          ),
        ],
      ),
    );
  }
}

/// 一行日志：等宽小字，时间 · 级别 · 模块 · 消息。
class _LogRowView extends StatelessWidget {
  const _LogRowView({required this.line});

  final DeckLogLine line;

  Color get _levelColor => switch (line.level) {
        DeckLogLevel.info => DeckPalette.accent,
        DeckLogLevel.warn => DeckPalette.warn,
        DeckLogLevel.error => DeckPalette.danger,
      };

  String get _time {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(line.at.hour)}:${two(line.at.minute)}:${two(line.at.second)}'
        '.${line.at.millisecond.toString().padLeft(3, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: 'Menlo',
      fontFamilyFallback: const ['SF Mono', 'Consolas', 'monospace'],
      fontSize: DeckType.caption,
      height: DeckType.line,
    );
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: DeckSpace.xl, vertical: DeckSpace.sm),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: DeckPalette.divider)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              _time,
              style: style.copyWith(color: DeckPalette.faint),
            ),
          ),
          SizedBox(
            width: 46,
            child: Text(
              line.level.tag,
              style: style.copyWith(
                color: _levelColor,
                fontWeight: FontWeight.w700,
                fontSize: DeckType.micro,
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: Text(
              line.tag,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(color: DeckPalette.sub),
            ),
          ),
          // 选中能力交给外层那一个 SelectionArea：这里只画文字，
          // 每行一个 SelectableText 的话，光手势和选区状态就够列表喝一壶。
          Expanded(
            child: Text(
              line.message,
              style: style.copyWith(color: DeckPalette.text),
            ),
          ),
        ],
      ),
    );
  }
}
