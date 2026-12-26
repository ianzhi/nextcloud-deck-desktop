// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_nc_deck/src/core/perf.dart';
import 'package:material_ui/material_ui.dart';

/// 页面渲染计时：包在页面最外层，把「挂载 → 第一帧画完 → 第二帧」记进日志。
///
/// 只做两件事，不改布局（child 原样返回），所以可以随手往任何页面上套：
/// - **首次上屏**：页面第一次挂载后画出来的耗时。看板、我的一天这些页面
///   第一次进是「现挂」的，这一笔就是用户等的那一下。
/// - **再次显示**：IndexedStack / 宽屏右栏那种「页面一直挂着、只换可见性」的
///   场景，第一次的耗时不代表切回来也慢，所以可见性翻转也记一帧。
class PerfPage extends StatefulWidget {
  const PerfPage({
    super.key,
    required this.name,
    required this.child,
    this.visible = true,
  });

  /// 日志里的名字，用小写短名：board / myDay / notifications / settings …
  final String name;

  final Widget child;

  /// 窄屏的 IndexedStack 里只有当前页是可见的；从不可见变可见时记一帧。
  final bool visible;

  @override
  State<PerfPage> createState() => _PerfPageState();
}

class _PerfPageState extends State<PerfPage> {
  final Stopwatch _sinceMount = Stopwatch();

  @override
  void initState() {
    super.initState();
    _sinceMount.start();
    if (Perf.enabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    }
  }

  void _report() {
    if (!mounted) return;
    Perf.write('page:${widget.name} 首次上屏 '
        '${_sinceMount.elapsedMilliseconds}ms${Perf.triggerHint}');
    // 第二帧：专门用来抓「先画骨架、下一帧又整块重画」那种两段式闪烁。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Perf.write('page:${widget.name} 第 2 帧 '
          '${_sinceMount.elapsedMilliseconds}ms');
    });
  }

  @override
  void didUpdateWidget(PerfPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 宽屏右栏换页时父级用的是同一个 PerfPage 位置，State 会被复用：
    // 名字变了就当成新页面重新计时，否则「切到设置」这类跳转一条日志都没有。
    if (oldWidget.name != widget.name) {
      _sinceMount
        ..reset()
        ..start();
      if (Perf.enabled) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _report());
      }
      return;
    }
    if (!oldWidget.visible && widget.visible && Perf.enabled) {
      // 这次可见性翻转发生在 build 里，紧接着的那一帧就是用户看到的画面。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Perf.write('page:${widget.name} 切到前台帧${Perf.triggerHint}');
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 首屏数据计时：数据一到位就记一笔「多少列、多少卡」。
///
/// 和 [PerfPage] 分开：页面可能是先画 loading、几百毫秒后才有内容，
/// 两者混在一条日志里就分不清「慢在界面」还是「慢在数据」。
/// [id] 变了（切到另一块看板）就当成新的一屏重新记。
class PerfDataReady extends StatefulWidget {
  const PerfDataReady({
    super.key,
    required this.name,
    required this.id,
    required this.detail,
    required this.child,
  });

  final String name;

  /// 数据身份（看板 id、账号 id）。变了才重新记，同一条数据反复重建不刷日志。
  final Object? id;

  /// 展示给日志的数量说明，例如 `7 列 / 21 卡`。
  final String detail;

  final Widget child;

  @override
  State<PerfDataReady> createState() => _PerfDataReadyState();
}

class _PerfDataReadyState extends State<PerfDataReady> {
  Object? _reported;
  final Stopwatch _sinceMount = Stopwatch();

  @override
  void initState() {
    super.initState();
    _sinceMount.start();
    _schedule();
  }

  @override
  void didUpdateWidget(PerfDataReady oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 名字换了（另一个数据源复用同一个位置）也要重新记一次。
    if (oldWidget.name != widget.name) {
      _reported = null;
      _sinceMount
        ..reset()
        ..start();
    }
    _schedule();
  }

  void _schedule() {
    if (_reported == widget.id) return;
    _reported = widget.id;
    if (!Perf.enabled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Perf.write('data:${widget.name} 首屏数据 ${widget.detail} · '
          '挂载后 ${_sinceMount.elapsedMilliseconds}ms${Perf.triggerHint}');
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
