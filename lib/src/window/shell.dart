// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/perf.dart';
import 'package:flutter_nc_deck/src/core/platform.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/providers/pomodoro.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_controller.dart';
import 'package:flutter_nc_deck/src/state/pomodoro_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// 首次打开时的默认窗口尺寸；之后以用户自己拖出来的为准。
const Size kWindowSize = Size(1180, 760);
const Size kMinWindowSize = Size(860, 520);

/// 窗口位置与尺寸的存储键。
const String kWindowBoundsKey = 'nc_deck_window_bounds';

/// 窗口 + 托盘的生命周期。整个 app 只有一个实例，main 里创建。
///
/// 这是一个**普通桌面应用窗口**：有标题栏与红绿灯按钮、出现在 Dock 与
/// Cmd+Tab 里、可以拖动缩放、失焦不会消失。托盘图标只是「快速唤出」的
/// 辅助入口，不再是应用的主要形态。
///
/// 用的是 window_manager 0.7 / tray_manager 0.9 之后的原生 API
/// （nativeapi）。旧版的 `windowManager` / `trayManager` 单例已经进了
/// legacy 桥接库，会在后续版本删掉，所以这里直接按新 API 写。
class ShellController {
  ShellController(this._container);

  final ProviderContainer _container;

  Window? _window;
  ListenerId? _windowListener;
  TrayIcon? _tray;
  ListenerId? _trayListener;
  ProviderSubscription<Object?>? _pomoSub;
  ProviderSubscription<Object?>? _pomoEnabledSub;

  bool _ready = false;
  bool _quitting = false;
  /// 上次给原生窗口刷过的亮暗，用来避免每帧都去写一遍。
  bool? _appliedDark;
  Timer? _boundsTimer;

  Future<void> setup() async {
    // 移动端没有原生窗口/托盘，窗口交给系统，这里什么都不做。
    if (!isDesktopPlatform) return;
    _window = WindowManager.instance.getCurrent();
    if (_window == null) return;
    _windowListener = _window!.addListener(_onWindowEvent);
    // 窗口属性设好再 show，不用再等一个 readyToShow 回调。
    unawaited(_setupWindow());
  }

  /// 托盘在首帧之后再挂：它只是「快速唤出」的辅助入口，
  /// 原生托盘创建（读图标、建菜单）没必占着启动时间。重复调用是安全的。
  Future<void> attachTray() async {
    if (!isDesktopPlatform || _tray != null) return;
    await _setupTray();
    DeckLog.instance.info('app', 'tray attached（${_tray == null ? '不可用' : 'ok'}）');
  }

  /// 读回上次的窗口矩形。尺寸比最小尺寸还小、或者坐标明显不合理就当没有。
  Future<Rect?> _loadBounds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(kWindowBoundsKey);
      if (raw == null || raw.isEmpty) return null;
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final width = (json['width'] as num?)?.toDouble() ?? 0;
      final height = (json['height'] as num?)?.toDouble() ?? 0;
      final left = (json['left'] as num?)?.toDouble() ?? 0;
      final top = (json['top'] as num?)?.toDouble() ?? 0;
      if (width < kMinWindowSize.width || height < kMinWindowSize.height) {
        return null;
      }
      // 外接屏拔掉后老坐标可能落在很远的地方，直接判定无效。
      if (left.abs() > 12000 || top.abs() > 12000) return null;
      return Rect.fromLTWH(left, top, width, height);
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveBounds() async {
    try {
      final window = _window;
      if (window == null) return;
      final bounds = window.bounds.toRect();
      if (bounds.width < 1 || bounds.height < 1) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        kWindowBoundsKey,
        jsonEncode({
          'left': bounds.left,
          'top': bounds.top,
          'width': bounds.width,
          'height': bounds.height,
        }),
      );
    } catch (_) {
      // 存不下来不影响使用，下次就用默认尺寸。
    }
  }

  /// 拖动/缩放很频繁，防抖后再落盘。
  void _scheduleSaveBounds() {
    _boundsTimer?.cancel();
    _boundsTimer = Timer(const Duration(milliseconds: 500), _saveBounds);
  }

  Future<void> _setupWindow() async {
    final window = _window;
    if (window == null) return;
    final loadSpan = Perf.span('win.loadBounds');
    final saved = await _loadBounds();
    loadSpan.end(note: saved == null ? '无存档' : '已还原');
    final propSpan = Perf.span('win.props');
    window.title = appName;
    window.titleBarStyle = TitleBarStyle.normal;
    window.isWindowControlButtonsVisible = true;
    window.minimumSize = kMinWindowSize.toNative();
    window.isResizable = true;
    window.isMovable = true;
    window.hasShadow = true;
    if (saved != null) {
      window.bounds = saved.toNative();
    } else {
      window.setSize(kWindowSize.toNative(), false);
      window.center();
    }
    propSpan.end();
    final showSpan = Perf.span('win.show');
    window.show();
    window.focus();
    showSpan.end();
    _ready = true;
  }

  /// 原生窗口底色 / 标题栏颜色跟着应用主题走。
  ///
  /// 不跟的话浅色主题下窗口还是深色底，切换主题、拖动缩放边缘时都会闪一下
  /// 黑边。主题（含跟随系统亮暗）变化后要再调一次。
  void applyTheme({required bool dark, required Color background}) {
    if (!isDesktopPlatform) return;
    final window = _window;
    if (window == null || _appliedDark == dark) return;
    _appliedDark = dark;
    window.backgroundColor = background.toNative();
    if (Platform.isWindows) {
      // Windows 11 的标题栏是自绘的，默认跟系统主题走；用户把应用强制成
      // 亮/暗时这里跟内容保持一致，不然会出现白标题栏配黑内容。
      window.setTitleBarColors(
        background.toNative(),
        (dark ? const Color(0xFFEDEDF2) : const Color(0xFF1B1B1F)).toNative(),
      );
    }
  }

  Future<void> _setupTray() async {
    // macOS 的托盘图标是模板图（系统按明暗自动上色）；Windows/Linux 的
    // 托盘区不认 isTemplate，模板黑图在深色任务栏上等于隐身，所以换成彩色图。
    final templateTray = Platform.isMacOS;
    final tray = TrayIcon.create();
    if (tray == null) return;
    _tray = tray;
    tray.icon = ImageAsset.fromAsset(
      templateTray
          ? 'assets/tray/tray_icon.png'
          : 'assets/tray/tray_icon_color.png',
    );
    tray.isIconTemplate = templateTray;
    tray.setTooltip(appName);
    tray.setContextMenu(_buildTrayMenu());
    tray.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
    tray.setVisible(true);
    _trayListener = tray.addListener((event) {
      if (event is TrayIconClickedEvent) showPanel();
    });

    // 只在阶段 / 运行状态 / 剩余分钟变化时重建原生菜单，不跟着每一秒刷。
    _pomoSub = _container.listen(
      pomodoroControllerProvider.select(
        (s) => (s.phase, s.running, s.remainingSeconds ~/ 60),
      ),
      (_, __) => refreshTrayMenu(),
    );
    // 功能总开关变化时也要重建菜单（关闭后整组番茄项消失）。
    _pomoEnabledSub = _container.listen(
      pomodoroSettingsProvider.select((s) => s.enabled),
      (_, __) => refreshTrayMenu(),
    );
  }

  Menu _buildTrayMenu() {
    final strings = DeckStrings.current;
    final menu = Menu.create();
    void add(String label, void Function() action) {
      final item = MenuItem.createWithLabelAndType(label, MenuItemType.normal);
      item?.addListener((event) {
        if (event is MenuItemClickedEvent) action();
      });
      menu?.addItem(item);
    }

    // 锁着的时候托盘只剩「把窗口叫出来」和「退出」：刷新、新建卡片、搜索、
    // 设置这些都是要看到内容的动作，锁屏期间不该从托盘绕进去。
    if (_container.read(lockedProvider)) {
      add(strings.trayShow, showPanel);
      menu?.addSeparator();
      add(strings.trayQuit, () => unawaited(quit()));
      return menu!;
    }

    add(strings.trayShow, showPanel);

    // 番茄钟组：仅在功能启用时构建。状态行（点击打开专注页）+ 高频操作。
    // 锁屏分支在上面已经提前 return，锁屏时不会构建这些动作。
    final pomoEnabled = _container.read(pomodoroSettingsProvider).enabled;
    if (pomoEnabled) {
      final pomo = _container.read(pomodoroControllerProvider);
      final pomoActions =
          _container.read(pomodoroControllerProvider.notifier);
      menu?.addSeparator();
      add(_pomodoroLabel(strings, pomo), () => unawaited(openPomodoro()));
      final pomoIdle = !pomo.running && pomo.periodStartedAt == null;
      if (pomoIdle) {
        add(strings.pomoTrayStartFocus,
            () => unawaited(pomoActions.resume()));
      } else if (pomo.running) {
        add(strings.pomoTrayPause, () => unawaited(pomoActions.pause()));
      } else {
        add(strings.pomoTrayResume, () => unawaited(pomoActions.resume()));
      }
      if (!pomoIdle) {
        add(strings.pomoTraySkip, () => unawaited(pomoActions.skip()));
        add(strings.pomoTrayStop, () => unawaited(pomoActions.stop()));
      }
      add(strings.pomoTrayOpen, () => unawaited(openPomodoro()));
    }

    menu?.addSeparator();
    add(strings.trayRefresh, () => unawaited(_refresh()));
    add(strings.addCard, () {
      _container.read(quickAddRequestProvider.notifier).state++;
      showPanel();
    });
    add(strings.searchTitle, () {
      // 面板要 BuildContext，这里只递一个令牌，界面侧监听到就弹。
      _container.read(searchRequestProvider.notifier).state++;
      showPanel();
    });
    menu?.addSeparator();
    add(strings.traySettings, () => unawaited(openSettings()));
    menu?.addSeparator();
    add(strings.trayQuit, () => unawaited(quit()));
    return menu!;
  }

  /// 托盘首行的番茄状态：`专注 24:59` / `短休息 04:59（已暂停）` / 空闲文案。
  String _pomodoroLabel(DeckStrings strings, PomoTimerState pomo) {
    if (!pomo.booted) return strings.pomoTrayIdle;
    if (!pomo.running && pomo.periodStartedAt == null) {
      return strings.pomoTrayIdle;
    }
    final phase = switch (pomo.phase) {
      PomoPhase.focus => strings.pomoPhaseFocus,
      PomoPhase.shortBreak => strings.pomoPhaseShort,
      PomoPhase.longBreak => strings.pomoPhaseLong,
    };
    final total = pomo.remainingSeconds;
    final mm = (total ~/ 60).toString().padLeft(2, '0');
    final ss = (total % 60).toString().padLeft(2, '0');
    final time = '$mm:$ss';
    if (!pomo.running) return '$phase $time · ${strings.pomoMiniPaused}';
    return '$phase $time';
  }

  Future<void> openPomodoro() async {
    if (!_container.read(pomodoroSettingsProvider).enabled) return;
    _container.read(panelViewProvider.notifier).state = PanelView.pomodoro;
    await showPanel();
  }

  /// 锁屏状态变了：菜单项跟着换一套（托盘菜单是原生的，改不了内容只能重建）。
  void refreshTrayMenu() {
    final tray = _tray;
    if (tray == null) return;
    tray.setContextMenu(_buildTrayMenu());
  }

  Future<void> _refresh() async {
    _container.read(panelErrorProvider.notifier).state = null;
    await _container.read(syncControllerProvider.notifier).flush();
    _container.invalidate(boardsProvider);
    _container.invalidate(boardRemoteProvider);
    await updateTooltip();
  }

  Future<void> updateTooltip() async {
    if (!isDesktopPlatform) return;
    final board = _container.read(boardProvider).valueOrNull;
    if (board == null) {
      _tray?.setTooltip(appName);
      _window?.title = appName;
      return;
    }
    final label = windowTitleFor(board.title, board.activeCardCount);
    _tray?.setTooltip(label);
    // 普通窗口把状态放在标题栏上，扫一眼就知道当前看板有多少卡片。
    _window?.title = label;
  }

  /// 把已有窗口重新拿到前台（最小化过就先还原）。
  Future<void> showPanel() async {
    final window = _window;
    if (!isDesktopPlatform || !_ready || window == null) return;
    if (window.isMinimized) window.restore();
    window.show();
    window.focus();
  }

  Future<void> openSettings() async {
    _container.read(panelViewProvider.notifier).state = PanelView.settings;
    await showPanel();
  }

  Future<void> quit() async {
    if (!isDesktopPlatform || _quitting) return;
    _quitting = true;
    // 退出前把窗口矩形落一次盘，别丢掉刚拖好的位置。
    _boundsTimer?.cancel();
    await _saveBounds();
    // 日志还有一截在缓冲里：直接 exit(0) 会把最后那几条（往往正是出事前的那几条）
    // 丢掉，所以先强制刷一次。
    await DeckLog.instance.flushNow();
    final tray = _tray;
    final trayListener = _trayListener;
    if (tray != null && trayListener != null) tray.removeListener(trayListener);
    tray?.dispose();
    _tray = null;
    exit(0);
  }

  void _onWindowEvent(WindowEvent event) {
    switch (event) {
      case WindowMovedEvent():
        _scheduleSaveBounds();
      case WindowResizedEvent():
        _scheduleSaveBounds();
      case WindowCloseRequestedEvent():
        // 普通窗口：点红点 / Cmd+W 就是关掉应用，不再"藏起来"。
        quit();
      default:
        break;
    }
  }

  void dispose() {
    _boundsTimer?.cancel();
    _pomoSub?.close();
    _pomoSub = null;
    _pomoEnabledSub?.close();
    _pomoEnabledSub = null;
    if (!isDesktopPlatform) return;
    final window = _window;
    final listener = _windowListener;
    if (window != null && listener != null) window.removeListener(listener);
    final tray = _tray;
    final trayListener = _trayListener;
    if (tray != null && trayListener != null) tray.removeListener(trayListener);
    _tray = null;
  }
}

/// main() 里创建，全局唯一。
late ShellController shell;
