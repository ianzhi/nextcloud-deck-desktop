// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'src/core/app_identity.dart';
import 'src/core/config.dart';
import 'src/core/schema_migrations.dart';
import 'src/di/deck_kernel.dart';
import 'src/state/providers.dart';
import 'src/state/updater_state.dart';
import 'src/ui/app_shell.dart';
import 'src/ui/theme.dart';
import 'src/window/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 内核负责依赖装配：备份/迁移、配置、钥匙串、客户端缓存都挂在它的服务里。
  // boot() 里跑的是「必须早于配置读取」的数据迁移。
  final kernel = createDeckKernel();
  await kernel.boot();
  final migration = kernel.services.get<DataMigrationReport>();

  await windowManager.ensureInitialized();

  final container = ProviderContainer(
    overrides: [appKernelProvider.overrideWithValue(kernel)],
  );
  if (migration.warnings.isNotEmpty) {
    container.read(dataNoticeProvider.notifier).state =
        migration.warnings.join('\n');
  }
  shell = ShellController(container);
  await shell.setup();

  // 一个账号都没有就直接进登录页；有账号的话看板视图会恢复各账号上次打开的看板。
  final initial = await container.read(settingsProvider.future);
  if (!initial.hasAccounts) {
    container.read(panelViewProvider.notifier).state = PanelView.settings;
  }

  // 看板数据变化时同步窗口标题 / 托盘提示。
  container.listen(
    boardProvider,
    (previous, next) => shell.updateTooltip(),
    fireImmediately: true,
  );

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const DeckApp(),
    ),
  );

  // 启动后静默查一次有没有新版本；查到只在设置页标出来，不弹窗、不自动下载。
  unawaited(container.read(updateControllerProvider.notifier).checkOnStart());

  // 上次退出前没发出去的写操作，启动后补发一次（网络不通就留着）。
  if (initial.hasAccounts) {
    unawaited(container.read(syncControllerProvider.notifier).flush());
  }
}

class DeckApp extends ConsumerWidget {
  const DeckApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final mode = settings?.themeMode ?? DeckThemeMode.system;
    final platform = MediaQuery.platformBrightnessOf(context);
    final dark = switch (mode) {
      DeckThemeMode.dark => true,
      DeckThemeMode.light => false,
      DeckThemeMode.system => platform == Brightness.dark,
    };

    return MaterialApp(
      title: appName,
      debugShowCheckedModeBanner: false,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      theme: buildDeckTheme(dark: dark),
      // 配色是全局可变状态，切亮暗时靠这个 key 整棵树重建。
      home: Scaffold(
        key: ValueKey('theme-${dark ? 'd' : 'l'}'),
        backgroundColor: DeckPalette.bg,
        body: const DeckShell(),
      ),
    );
  }
}
