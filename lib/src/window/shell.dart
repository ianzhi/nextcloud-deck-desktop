// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../core/app_identity.dart';
import '../core/platform.dart';
import '../i18n/deck_strings.dart';
import '../state/providers.dart';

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
class ShellController with TrayListener, WindowListener {
  ShellController(this._container);

  final ProviderContainer _container;

  bool _ready = false;
  bool _quitting = false;
  Timer? _boundsTimer;

  Future<void> setup() async {
    // 移动端没有原生窗口/托盘，窗口交给系统，这里什么都不做。
    if (!isDesktopPlatform) return;
    await windowManager.ensureInitialized();
    windowManager.addListener(this);
    // waitUntilReadyToShow 的回调要等窗口就绪，不能阻塞 main()。
    unawaited(_setupWindow());
    await _setupTray();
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
      final bounds = await windowManager.getBounds();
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
    final saved = await _loadBounds();
    await windowManager.waitUntilReadyToShow(
      WindowOptions(
        size: saved?.size ?? kWindowSize,
        minimumSize: kMinWindowSize,
        center: saved == null,
        title: appName,
        titleBarStyle: TitleBarStyle.normal,
        windowButtonVisibility: true,
        backgroundColor: const Color(0xFF17171B),
      ),
      () async {
        await windowManager.setResizable(true);
        await windowManager.setMovable(true);
        await windowManager.setHasShadow(true);
        await windowManager.setTitle(appName);
        if (saved != null) {
          await windowManager.setPosition(saved.topLeft);
        }
        await windowManager.show();
        await windowManager.focus();
        _ready = true;
      },
    );
  }

  Future<void> _setupTray() async {
    // macOS 的托盘图标是模板图（系统按明暗自动上色）；Windows/Linux 的
    // 托盘区不认 isTemplate，模板黑图在深色任务栏上等于隐身，所以换成彩色图。
    final templateTray = Platform.isMacOS;
    await trayManager.setIcon(
      templateTray
          ? 'assets/tray/tray_icon.png'
          : 'assets/tray/tray_icon_color.png',
      isTemplate: templateTray,
    );
    await trayManager.setToolTip(appName);
    await trayManager.setContextMenu(Menu(items: [
      MenuItem(
          key: 'show',
          label: DeckStrings.current.trayShow,
          onClick: (_) => showPanel()),
      MenuItem(
          key: 'refresh',
          label: DeckStrings.current.trayRefresh,
          onClick: (_) => _refresh()),
      MenuItem(
          key: 'newCard',
          label: DeckStrings.current.addCard,
          onClick: (_) {
            _container.read(quickAddRequestProvider.notifier).state++;
            showPanel();
          }),
      MenuItem(
          key: 'search',
          label: DeckStrings.current.searchTitle,
          onClick: (_) {
            // 面板要 BuildContext，这里只递一个令牌，界面侧监听到就弹。
            _container.read(searchRequestProvider.notifier).state++;
            showPanel();
          }),
      MenuItem.separator(),
      MenuItem(
          key: 'settings',
          label: DeckStrings.current.traySettings,
          onClick: (_) => openSettings()),
      MenuItem.separator(),
      MenuItem(
          key: 'quit',
          label: DeckStrings.current.trayQuit,
          onClick: (_) => quit()),
    ]));
    trayManager.addListener(this);
  }

  Future<void> _refresh() async {
    _container.read(panelErrorProvider.notifier).state = null;
    await _container.read(syncControllerProvider.notifier).flush();
    _container.invalidate(boardsProvider);
    _container.invalidate(boardProvider);
    await updateTooltip();
  }

  Future<void> updateTooltip() async {
    if (!isDesktopPlatform) return;
    final board = _container.read(boardProvider).valueOrNull;
    if (board == null) {
      await trayManager.setToolTip(appName);
      await windowManager.setTitle(appName);
      return;
    }
    final label = windowTitleFor(board.title, board.activeCardCount);
    await trayManager.setToolTip(label);
    // 普通窗口把状态放在标题栏上，扫一眼就知道当前看板有多少卡片。
    await windowManager.setTitle(label);
  }

  /// 把已有窗口重新拿到前台（最小化过就先还原）。
  Future<void> showPanel() async {
    if (!isDesktopPlatform || !_ready) return;
    if (await windowManager.isMinimized()) {
      await windowManager.restore();
    }
    await windowManager.show();
    await windowManager.focus();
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
    await trayManager.destroy();
    await windowManager.destroy();
    exit(0);
  }

  // --- TrayListener ---

  @override
  void onTrayIconMouseDown() {
    showPanel();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }

  // --- WindowListener ---

  @override
  void onWindowResize() => _scheduleSaveBounds();

  @override
  void onWindowMove() => _scheduleSaveBounds();

  @override
  void onWindowClose() {
    // 普通窗口：点红点 / Cmd+W 就是关掉应用，不再"藏起来"。
    quit();
  }

  void dispose() {
    _boundsTimer?.cancel();
    if (!isDesktopPlatform) return;
    windowManager.removeListener(this);
    trayManager.removeListener(this);
  }
}

/// main() 里创建，全局唯一。
late ShellController shell;
