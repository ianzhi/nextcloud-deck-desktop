// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_nc_deck/src/core/app_paths.dart';
import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/core/config.dart';
import 'package:flutter_nc_deck/src/core/deck_log.dart';
import 'package:flutter_nc_deck/src/core/late_queue.dart';
import 'package:flutter_nc_deck/src/core/perf.dart';
import 'package:flutter_nc_deck/src/core/platform.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/state/updater_state.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/pages/app_shell.dart';
import 'package:flutter_nc_deck/src/window/shell.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  // 启动计时：从这一行到首帧、再到各项后台活各自花了多久，全部记进日志
  // （tag=perf）。只在非 release 构建里打开，production 包没有这些开销。
  Perf.start();

  final binding = Perf.span('boot.binding');
  WidgetsFlutterBinding.ensureInitialized();
  binding.end();
  // 帧耗时统计（build / raster 分开记），release 里不挂回调。
  PerfFrames.attach();

  // 内核负责依赖装配：备份/迁移、配置、钥匙串、客户端缓存都挂在它的服务里。
  // boot() 里跑的是「必须早于配置读取」的数据迁移。
  // 系统语言 → 应用语言（只认中文，其余回退英语）。core 层也读这个句柄。
  final localeSpan = Perf.span('boot.locale');
  final locale = DeckStrings.resolve(
    WidgetsBinding.instance.platformDispatcher.locale,
  );
  DeckStrings.current = DeckStrings.forLocale(locale);
  localeSpan.end(note: locale.languageCode);

  // 应用目录尽早把请求发出去（不等）：日志、缓存库、迁移都要用它，
  // 单飞一次比各自排队省得多。
  AppPaths.warmUp();

  // 日志目录在后台接上，不挡启动。
  //
  // 实测首次 `getApplicationSupportDirectory()` 在启动时要约 190ms：它是一次
  // 平台通道往返，而那会儿平台线程正忙着建窗口、跑 NSApp 启动流程。这口等待
  // 和用户能看见的东西无关，所以改成发出去就不管；这段时间的日志先进内存
  // 缓冲，目录一到位就一次性补写（DeckLog.add 在未绑目录时也会收着）。
  unawaited(_attachLogs());

  // 日志是「攒一批再写」的：切后台、被系统挂起/杀掉之前先把这批刷下去，
  // 否则移动端退出时最后几十条会跟着进程一起没。桌面端退出走 shell.quit()。
  _logLifecycle ??= AppLifecycleListener(
    onHide: DeckLog.instance.flushNow,
    onPause: DeckLog.instance.flushNow,
    onDetach: DeckLog.instance.flushNow,
  );

  // 未捕获异常也要落盘——用户报「闪退」时，这几行往往是唯一线索。
  final previousOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    DeckLog.instance.error(
      'crash',
      '${details.exceptionAsString()} ← ${details.library}'
          '${details.context == null ? '' : '（${details.context}）'}',
    );
    previousOnError?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    DeckLog.instance.error('crash', logDescribe(error, stack));
    return false;
  };

  // 容器先建，再让它自己把启动前必须完成的事（老数据搬家、结构迁移）
  // 跑完——这些以前是内核的 boot 阶段，现在就是图里的一个 FutureProvider。
  final containerSpan = Perf.span('boot.container');
  final container = ProviderContainer();
  final migration = await container.read(bootProvider.future);
  containerSpan.end(
    note:
        migration.warnings.isEmpty ? null : '迁移警告 ${migration.warnings.length}',
  );
  if (migration.warnings.isNotEmpty) {
    container.read(dataNoticeProvider.notifier).state =
        migration.warnings.join('\n');
  }
  shell = ShellController(container);

  // 窗口属性（尺寸/位置/标题栏样式）必须早于 runApp，否则会看到窗口先跳一下。
  final shellSpan = Perf.span('boot.window');
  await shell.setup();
  shellSpan.end();

  // 一个账号都没有就直接进登录页；有账号的话看板视图会恢复各账号上次打开的看板。
  final settingsSpan = Perf.span('boot.settings');
  final initial = await container.read(settingsProvider.future);
  if (!initial.hasAccounts) {
    container.read(panelViewProvider.notifier).state = PanelView.settings;
  }
  settingsSpan.end(
    note:
        '${initial.hasAccounts ? '已登录' : '未登录'} · ${initial.accounts.length} 账号',
  );

  // 锁屏要在首帧之前定下来：用刚读到的设置判一次，第一帧就是锁屏，
  // 而不是先把看板画出来再盖上一层。
  container.read(lockControllerProvider.notifier).primeStartup(initial);

  // 记一笔：到这里为止是「窗口能画出来之前必须做完」的全部代价。
  Perf.mark('boot.runApp');
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const DeckApp(),
    ),
  );

  // 到这里为止只做了「窗口能画出来就必须做」的事：binding、语言、内核装配
  // （含数据迁移）、窗口属性、设置读取。剩下的都不紧急，等首帧出来再说。
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Perf.mark('boot.first-frame');
    _afterFirstFrame(container, initial);
  });
}

/// 首帧之后的顺手活。
///
/// 这些活单看都很便宜（建目录 1ms、开库几十毫秒），但以前是「各自带个延时、
/// 谁到点谁发」，实测启动那 0.3~1 秒里它们会撞在一起：同一句 `create` 在
/// 启动瞬间要 74~559ms、在安静时刻只要 1ms —— 差的是主 isolate 上排队的
/// 完成回调，不是磁盘。
///
/// 所以改成两条错峰车道：车道内一次只跑一件，前一件跑完再等一会儿才发下一件。
/// 碰本地磁盘/主线程的走 io 车道，要联网的走 net 车道，两条车道互不阻塞。
void _afterFirstFrame(ProviderContainer container, DeckSettings initial) {
  final io = LateQueue(name: 'io', gap: const Duration(milliseconds: 120));
  // 网络车道晚 600ms 起步：先把界面上的活让开，再开始连服务器。
  // 拆成两条：通知长连接的握手可能要一两秒，别把日历和更新检查一起堵在后面。
  final net = LateQueue(
    name: 'net',
    gap: const Duration(milliseconds: 200),
    startAfter: const Duration(milliseconds: 600),
  );
  final netBg = LateQueue(
    name: 'net.bg',
    gap: const Duration(milliseconds: 200),
    startAfter: const Duration(milliseconds: 1400),
  );

  // 生物认证能力探测：首帧之后问系统一次，之后设置页打开时还会再对一次。
  io.add('lock.biometric', () async {
    await container
        .read(biometricProvider)
        .probe(reason: DeckStrings.current.lockBiometricDefault);
  });

  // 锁屏状态变了：托盘菜单换成锁定版，窗口标题也不该继续报卡片数。
  container.listen<bool>(
    lockedProvider,
    (previous, next) {
      shell.refreshTrayMenu();
    },
    fireImmediately: true,
  );

  // 键盘也算「人在用」。这条只是记活动，不拦任何键：真正拦键的是锁屏层。
  HardwareKeyboard.instance.addHandler((event) {
    if (event is KeyDownEvent) {
      container.read(lockControllerProvider.notifier).noteActivity();
    }
    return false;
  });

  // 看板数据变化时同步窗口标题 / 托盘提示（纯监听，不占时间）。
  container.listen(
    boardProvider,
    (previous, next) => shell.updateTooltip(),
    fireImmediately: true,
  );

  // 缓存库排在本地车道第一位：看板首屏数据要读它，而 ensureOpen 是单飞的，
  // 先把它烧起来，看板那边 await 的是同一个 Future，不用自己再等一次开库。
  io.add('cache.open', () async {
    final span = Perf.span('late.cache.open');
    await container.read(localStoreProvider)?.ensureOpen();
    span.end();
  });

  // 日志按用户设置（开关/跨度/上限）对齐一次，并记下启动现场。
  // 主进程早先已经 attach 过目录，这里的 configure 只是改配置，
  // 所以慢一步不影响「闪退前那几行」还能落盘。
  io.add('log-align', () async {
    final span = Perf.span('late.log-align');
    await container.read(logServiceProvider).start();
    span.end();
    Perf.flushBuffer();
    DeckLog.instance.info(
        'app',
        'start $appVersion · ${Platform.operatingSystem} '
            '${Platform.operatingSystemVersion}');
    DeckLog.instance.info(
        'app',
        'accounts=${initial.accounts.length} · theme=${initial.themeMode.id} · '
            'lang=${initial.language.id}');
  });

  // 托盘只是「快速唤出」的辅助入口，最后挂上去没人看得出来。
  io.add('tray', () async {
    final span = Perf.span('late.tray');
    await shell.attachTray();
    span.end();
  });

  // 系统日历的读回：启动后对一次，之后每次切回前台对一次（60 秒内不重复）。
  CalendarSyncResumeWatcher(container).attach();

  // 下面这些都要联网或碰系统能力，先把实例取出来（纯构造，不发请求）。
  final sync = container.read(syncControllerProvider.notifier);
  final updater = supportsSelfUpdate
      ? container.read(updateControllerProvider.notifier)
      : null;
  final serverNotifications = initial.hasAccounts
      ? container.read(serverNotificationServiceProvider)
      : null;
  final calendar = container.read(calendarSyncProvider);

  // 上次退出前没发出去的写操作，补发一次（网络不通就留着）。
  if (initial.hasAccounts) {
    net.add('sync.flush', () async {
      final span = Perf.span('late.sync.flush');
      await sync.flush();
      span.end();
    });
  }

  // 服务器通知：有 notify_push 就走长连接，没有就定时轮询。
  if (serverNotifications != null) {
    net.add('notify.restart', () async {
      final span = Perf.span('late.notify.restart');
      await serverNotifications.restart();
      span.end();
    });
  }

  // 系统日历对账要读一遍系统日历，比更新检查更贴近日常使用，所以排在前面。
  netBg.add('calendar.pull', () async {
    final span = Perf.span('late.calendar.pull');
    await calendar.pullChanges();
    span.end();
  });

  // 静默查一次有没有新版本；查到只在通知里/设置页标出来，不弹窗、不自动下载。
  // 更新只针对桌面安装包，移动端走应用商店，不查。
  if (updater != null) {
    netBg.add('update.check', () async {
      final span = Perf.span('late.update.check');
      await updater.checkOnStart();
      span.end();
    });
  }

  // 五秒后把启动链路压成一行：跨版本对比启动速度时只看这一行就够。
  unawaited(Future<void>.delayed(
    const Duration(seconds: 5),
    Perf.summary,
  ));
}

/// 把日志绑到应用支持目录下的 `logs/`。
///
/// 单独拎出来是为了能「发出去不等它」：一次平台通道往返 + 建目录，启动时那条
/// 线程正忙，白等 200ms 不划算。这期间的日志进内存缓冲，绑上后一次补写。
Future<void> _attachLogs() async {
  final span = Perf.span('boot.log-attach');
  try {
    final support = await AppPaths.support();
    await DeckLog.instance.attach(
      Directory('${support.path}/logs'),
      const DeckLogConfig(),
    );
  } catch (e) {
    // 拿不到应用目录时日志就不落盘，业务照常。
    DeckLog.instance.warn('app', '日志目录不可用：$e');
  }
  // attach 之前打的刻度还在 Perf 的内存缓冲里，先补写回去，再收尾这一段。
  Perf.flushBuffer();
  span.end(note: DeckLog.instance.ready ? 'ok' : '无目录');
}

/// 日志的生命周期守卫：只要活到进程结束，别让 GC 把监听回收掉。
AppLifecycleListener? _logLifecycle;

/// 只在应用重新回到前台时才对一次日历：日程改动都发生在应用外面，
/// 用户改完切回来刚好。
class CalendarSyncResumeWatcher with WidgetsBindingObserver {
  CalendarSyncResumeWatcher(this._container);

  final ProviderContainer _container;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  void attach() => WidgetsBinding.instance.addObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final now = DateTime.now();
    if (now.difference(_last) < const Duration(seconds: 60)) return;
    _last = now;
    unawaited(_container.read(calendarSyncProvider).pullChanges());
  }
}

class DeckApp extends ConsumerWidget {
  const DeckApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final span = Perf.spanOnce('frame.app');
    final built = PerfBuild.measure('app.root', () => _build(context, ref));
    span?.end();
    return built;
  }

  Widget _build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).valueOrNull;
    final mode = settings?.themeMode ?? DeckThemeMode.system;
    final accent = settings?.accent ?? DeckAccent.blue;
    final platform = MediaQuery.platformBrightnessOf(context);
    final strings = ref.watch(stringsProvider);
    final locale = ref.watch(localeProvider);
    final dark = switch (mode) {
      DeckThemeMode.dark => true,
      DeckThemeMode.light => false,
      DeckThemeMode.system => platform == Brightness.dark,
    };

    // 原生窗口底色跟着主题走（浅色主题下不要闪一下深色），
    // 放进帧后回调，避免在 build 里直接调原生。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isDesktopPlatform) {
        shell.applyTheme(dark: dark, background: DeckPalette.bg);
      }
    });

    return DeckStringsScope(
      strings: strings,
      child: MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('zh')],
        // 系统语言不在支持列表里时用英语，而不是让平台随便挑一个。
        localeListResolutionCallback: (locales, _) => DeckStrings.resolve(
            locales?.isNotEmpty == true ? locales!.first : const Locale('en')),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        theme: buildDeckTheme(dark: dark, accent: accent),
        // 字号默认跟系统走；用户自己选了档位就按他的倍率，不再叠加系统缩放。
        builder: (context, child) {
          // 桌面端的「跟随系统」等于标准（系统不给字号），这里统一按实际生效
          // 的那一档取倍率，免得两边各自解释一遍。
          final factor = (settings?.textSize ?? DeckTextSize.system)
              .resolved(systemScalesText: isMobilePlatform)
              .factor;
          if (factor == null) return child!;
          return MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(factor)),
            child: child!,
          );
        },
        // 配色是全局可变状态，切亮暗时靠这个 key 整棵树重建。
        home: AnnotatedRegion<SystemUiOverlayStyle>(
          // 没有 AppBar，系统栏（状态栏 / 手势条）的图标颜色得自己声明，
          // 否则深色主题上会出现深色图标配深色背景。
          value: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
            statusBarBrightness: dark ? Brightness.dark : Brightness.light,
            systemNavigationBarColor: DeckPalette.bg,
            systemNavigationBarIconBrightness:
                dark ? Brightness.light : Brightness.dark,
          ),
          child: Scaffold(
            // 强调色也是静态配色的一部分，跟着一起进 key 才会整棵树重建。
            key: ValueKey('theme-${dark ? 'd' : 'l'}-${accent.id}'),
            backgroundColor: DeckPalette.bg,
            // 记录指针按下时刻：页面首帧日志里那个「点击后 Xms」就是从这里算的，
            // 也就是用户真正等的那一段。translucent 不挡子级命中原有的手势。
            body: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (_) {
                Perf.noteInput();
                ref.read(lockControllerProvider.notifier).noteActivity();
              },
              // 滚轮也算「人在用」：只认点击的话，光看板滚两下就被锁了。
              onPointerSignal: (_) =>
                  ref.read(lockControllerProvider.notifier).noteActivity(),
              child: const DeckShell(),
            ),
          ),
        ),
      ),
    );
  }
}
