// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_nc_deck/src/core/app_identity.dart';
import 'package:flutter_nc_deck/src/i18n/deck_strings.dart';
import 'package:path_provider/path_provider.dart';

/// 自动更新：读 GitHub Release → 下载 dmg → 校验 → 换包 → 重启。
///
/// 为什么不用 Sparkle：
/// Sparkle 要求新旧两个包的**代码签名身份一致**，而本项目是 `CODE_SIGN_IDENTITY = "-"`
/// （本地 ad-hoc 签名，没有 Apple 开发者账号）。身份比对必然失败。
/// 所以这里自己做一套：GitHub 的 HTTPS + Release 里的 sha256 作为完整性校验，
/// 换包用一个在应用退出后运行的小脚本完成。
///
/// 已知边界（`docs/auto-update.md` 里写得更细）：sha256 与 dmg 同源，
/// 只能防下载过程中损坏/被中间人替换，防不了仓库本身被攻破。
class UpdateException implements Exception {
  UpdateException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 一次发布里我们关心的信息。
class UpdateRelease {
  const UpdateRelease({
    required this.version,
    required this.notes,
    required this.dmgUrl,
    required this.sha256Url,
    required this.sizeBytes,
    this.publishedAt,
  });

  /// 形如 `0.1.1`（已去掉 tag 的 `v` 前缀）。
  final String version;
  final String notes;
  final String dmgUrl;
  final String sha256Url;
  final int sizeBytes;
  final DateTime? publishedAt;

  String get sizeText {
    if (sizeBytes <= 0) return '';
    final mb = sizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }
}

/// 版本号比较：`0.1.10` > `0.1.9`，返回 >0 表示 [a] 更新。
///
/// 只比较数字段，`0.2.0-beta.1` 里的预发布标记按「同版本」处理 ——
/// 这个项目不发预发布版本，不需要完整 semver 语义。
int compareVersions(String a, String b) {
  List<int> parts(String v) {
    final core = v.split('+').first.split('-').first.trim();
    return core
        .split('.')
        .map((s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
  }

  final pa = parts(a), pb = parts(b);
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x.compareTo(y);
  }
  return 0;
}

/// 默认的发布源。`DECK_UPDATE_FEED` 可以覆盖（自建镜像、本地测试用）。
const String defaultFeedUrl =
    'https://api.github.com/repos/ianzhi/nextcloud-deck-desktop/releases/latest';

class UpdateService {
  UpdateService({
    Dio? dio,
    String? feedUrl,
    String? runningAppPath,
    Directory? cacheDir,
  })  : _dio =
            dio ?? Dio(BaseOptions(receiveTimeout: const Duration(minutes: 5))),
        feedUrl = feedUrl ??
            Platform.environment['DECK_UPDATE_FEED'] ??
            defaultFeedUrl,
        runningAppPath = runningAppPath ?? _detectRunningAppPath(),
        _cacheDir = cacheDir;

  final Dio _dio;
  final String feedUrl;

  /// 当前正在运行的这个 `.app` 的绝对路径。换包时替换的就是它。
  final String? runningAppPath;

  Directory? _cacheDir;
  File? _logFile;

  /// 更新过程的流水账，写在 `updates/update.log`。
  ///
  /// 「更新失败」这种问题，用户看到的只有一句提示；把每一步（查、下、验、挂、换）
  /// 都记下来，事后能自己对日志，也方便有人来提 issue 时直接贴给我们。
  void log(String message) {
    final line = '[${DateTime.now().toIso8601String()}] $message\n';
    try {
      final file = _logFile ??=
          File('${_cacheDir?.path ?? _fallbackLogDir()}/update.log');
      if (file.existsSync() && file.lengthSync() > 200 * 1024) {
        file.writeAsStringSync('');
      }
      file.writeAsStringSync(line, mode: FileMode.append);
    } catch (_) {
      // 日志写不进去不能影响更新本身
    }
    if (Platform.environment['DECK_UPDATE_DEBUG'] == '1') {
      stderr.write(line);
    }
  }

  String _fallbackLogDir() {
    try {
      final home = Platform.environment['HOME'] ?? '/tmp';
      final dir = Directory('$home/Library/Logs/DeckDesktop');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      _cacheDir = dir;
      return dir.path;
    } catch (_) {
      return Directory.systemTemp.path;
    }
  }

  /// 从可执行文件位置倒推：`Foo.app/Contents/MacOS/Foo` → `Foo.app`。
  static String? _detectRunningAppPath() {
    try {
      final exe = Platform.resolvedExecutable;
      final macosDir = Directory(exe).parent;
      final contents = macosDir.parent;
      final app = contents.parent;
      if (app.path.endsWith('.app') && contents.path.endsWith('Contents')) {
        return app.path;
      }
    } catch (_) {
      // 测试环境、或不是从 .app 里启动（flutter run）都走这里
    }
    return null;
  }

  /// 能不能自己换包：得从 .app 里启动，且所在目录可写（一般在 /Applications）。
  bool get canSelfUpdate {
    final path = runningAppPath;
    if (path == null) {
      log('canSelfUpdate=false：不是从 .app 启动');
      return false;
    }
    try {
      final app = Directory(path);
      if (!app.existsSync()) {
        log('canSelfUpdate=false：$path 不存在');
        return false;
      }
      final parent = app.parent;
      // 用「能不能在父目录里建文件」来判断写权限，比查 mode 位可靠
      final probe = File('${parent.path}/.deck-write-probe-$pid');
      probe.writeAsStringSync('');
      probe.deleteSync();
      return true;
    } catch (e) {
      log('canSelfUpdate=false：父目录不可写（$e）');
      return false;
    }
  }

  Future<Directory> cacheDirectory() async {
    if (_cacheDir != null) return _cacheDir!;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/updates');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return _cacheDir = dir;
  }

  /// 读最新发布。返回 null 表示「没有更新的版本」。
  Future<UpdateRelease?> check({String currentVersion = appVersion}) async {
    log('检查更新：$feedUrl（当前 $currentVersion）');
    final Response<dynamic> res;
    try {
      res = await _dio.get<dynamic>(
        feedUrl,
        options: Options(
          headers: {
            'Accept': 'application/vnd.github+json',
            'User-Agent': appUserAgent,
          },
          // 304 / 404 之类都要看得见，不要直接抛
          validateStatus: (code) => code != null && code < 500,
        ),
      );
    } on DioException catch (e) {
      throw UpdateException('${DeckStrings.current.updateGitHubUnreachable}: '
          '${e.message ?? e.type.name}');
    }

    if (res.statusCode == 404) {
      throw UpdateException(DeckStrings.current.updateNoRelease);
    }
    if (res.statusCode != 200) {
      throw UpdateException(
          DeckStrings.current.updateCheckHttp(res.statusCode ?? 0));
    }

    final body = res.data;
    final map = body is Map<String, dynamic>
        ? body
        : body is String
            ? jsonDecode(body) as Map<String, dynamic>
            : null;
    if (map == null) throw UpdateException(DeckStrings.current.updateBadFeed);

    final release = parseRelease(map);
    if (release == null) {
      // 只认「最新发布」这一个源，不往旧版本回退：回退可能装到更旧的包，
      // 也会绕过发布流程。修法是保证打包机每次都把 macOS 包传上来（release.yml）。
      throw UpdateException(DeckStrings.current.updateNoMacAsset);
    }
    if (compareVersions(release.version, currentVersion) <= 0) {
      log('已是最新：远端 ${release.version}');
      return null;
    }
    log('发现新版本 ${release.version}（${release.sizeText}）');
    return release;
  }

  /// 当前机器该下哪种包：Apple 芯片用 `-macos-arm64.dmg`，Intel 用 `-macos-x64.dmg`。
  static String macAssetSuffix({Abi? abi}) {
    final current = abi ?? Abi.current();
    return current == Abi.macosX64 ? 'x64' : 'arm64';
  }

  /// 从 GitHub Release JSON 里挑出 dmg 与 sha256。抽成静态方法便于单测。
  ///
  /// 优先本机架构那一份；发布里只有通用包 `-macos.dmg` 时用它
  /// （0.4.14 及更早的版本是这么发的，得让那些用户能升上来）。
  static UpdateRelease? parseRelease(Map<String, dynamic> map, {Abi? abi}) {
    final tag = (map['tag_name'] ?? map['tag'] ?? '') as String;
    if (tag.isEmpty) return null;
    final version = tag.startsWith('v') ? tag.substring(1) : tag;

    final assets = (map['assets'] as List?) ?? const [];

    /// 从资产列表里取某个文件名的下载地址（没有就返回 null）。
    String? urlOf(String fileName) {
      for (final raw in assets) {
        if (raw is! Map) continue;
        if ((raw['name'] ?? '') != fileName) continue;
        final url = (raw['browser_download_url'] ?? raw['url'] ?? '') as String;
        if (url.isNotEmpty) return url;
      }
      return null;
    }

    // 本机架构优先，其次通用包（老版本发布里只有通用包）。
    // 没有 sha256 的那份直接不考虑 —— 没校验的包不装。
    final candidates = [
      '-macos-${macAssetSuffix(abi: abi)}.dmg',
      '-macos.dmg',
    ];
    String? dmg, sha;
    var size = 0;
    for (final suffix in candidates) {
      for (final raw in assets) {
        if (raw is! Map) continue;
        final name = (raw['name'] ?? '') as String;
        if (!name.endsWith(suffix)) continue;
        final url = (raw['browser_download_url'] ?? raw['url'] ?? '') as String;
        if (url.isEmpty) continue;
        final sum = urlOf('$name.sha256');
        if (sum == null) continue;
        dmg = url;
        sha = sum;
        size = (raw['size'] as num?)?.toInt() ?? 0;
        break;
      }
      if (dmg != null) break;
    }
    if (dmg == null) return null;
    if (sha == null) return null;

    return UpdateRelease(
      version: version,
      notes: ((map['body'] ?? '') as String).trim(),
      dmgUrl: dmg,
      sha256Url: sha,
      sizeBytes: size,
      publishedAt: DateTime.tryParse((map['published_at'] ?? '') as String),
    );
  }

  /// 下载 dmg 并核对 sha256。校验不过就删掉，绝不往下走。
  Future<File> download(
    UpdateRelease release, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    final dir = await cacheDirectory();
    final file = File('${dir.path}/Deck-Desktop-${release.version}.dmg');
    if (file.existsSync()) file.deleteSync();

    try {
      await _dio.download(
        release.dmgUrl,
        file.path,
        cancelToken: cancelToken,
        onReceiveProgress: onProgress,
        options: Options(headers: {'User-Agent': appUserAgent}),
      );
    } on DioException catch (e) {
      if (file.existsSync()) file.deleteSync();
      throw UpdateException('${DeckStrings.current.updateDownloadFailed}: '
          '${e.message ?? e.type.name}');
    }

    log('下载完成：${file.path}（${file.lengthSync()} 字节）');
    final expected = await _fetchChecksum(release);
    final actual = await sha256HexOfFile(file);
    log('sha256 期望 ${expected ?? "(缺失)"} / 实际 $actual');
    if (expected != null && expected != actual) {
      file.deleteSync();
      throw UpdateException(DeckStrings.current.updateChecksumMismatch);
    }
    return file;
  }

  Future<String?> _fetchChecksum(UpdateRelease release) async {
    try {
      final res = await _dio.get<String>(
        release.sha256Url,
        options: Options(
          responseType: ResponseType.plain,
          headers: {'User-Agent': appUserAgent},
        ),
      );
      final text = res.data ?? '';
      final match = RegExp(r'[a-fA-F0-9]{64}').firstMatch(text);
      return match?.group(0)?.toLowerCase();
    } catch (_) {
      // 拿不到校验和时退回「只保证下载完整」——dio 会因长度不符报错
      return null;
    }
  }

  /// 挂载 dmg，把里面的 `.app` 拷到缓存目录，再卸载。返回新 app 的路径。
  Future<String> extractApp(File dmg) async {
    final dir = await cacheDirectory();
    final mountPoint = Directory('${dir.path}/mnt');
    if (mountPoint.existsSync()) {
      mountPoint.deleteSync(recursive: true);
    }
    mountPoint.createSync(recursive: true);

    var attached = false;
    try {
      final attach = await Process.run('hdiutil', [
        'attach',
        '-nobrowse',
        '-readonly',
        '-noverify',
        '-mountpoint',
        mountPoint.path,
        dmg.path,
      ]);
      if (attach.exitCode != 0) {
        throw UpdateException(
            '${DeckStrings.current.updateMountFailed}: ${attach.stderr}');
      }
      attached = true;

      final apps = mountPoint
          .listSync()
          .whereType<Directory>()
          .where((d) => d.path.endsWith('.app'))
          .toList();
      if (apps.isEmpty) {
        throw UpdateException(DeckStrings.current.updateNoAppInPackage);
      }
      log('挂载成功，包内有 ${apps.first.path}');

      final payload = Directory('${dir.path}/payload');
      if (payload.existsSync()) payload.deleteSync(recursive: true);
      payload.createSync(recursive: true);

      final newApp = '${payload.path}/${apps.first.uri.pathSegments.last}';
      // ditto 保留符号链接与扩展属性；cp -R 会把框架的签名结构弄坏
      final copy = await Process.run('ditto', [apps.first.path, newApp]);
      if (copy.exitCode != 0) {
        throw UpdateException(
            '${DeckStrings.current.updateUnpackFailed}: ${copy.stderr}');
      }
      return newApp;
    } finally {
      if (attached) {
        await Process.run('hdiutil', ['detach', mountPoint.path, '-force']);
      }
    }
  }

  /// 交给外部脚本完成「等旧进程退出 → 换包 → 打开新版本」，然后本进程退出。
  ///
  /// [relaunch] 为 false 时只换包不重开（测试用）。
  Future<File> installAndRestart(
    String newAppPath, {
    bool relaunch = true,
    Duration exitDelay = const Duration(milliseconds: 400),
    // 测试用：换包脚本要等「旧进程」退出，探针里得给一个已死的 pid
    int? pidOverride,
  }) async {
    final target = runningAppPath;
    if (target == null) {
      throw UpdateException(DeckStrings.current.updateNotFromApp);
    }

    final dir = await cacheDirectory();
    final script = File('${dir.path}/swap.sh');
    final log = File('${dir.path}/swap.log');
    script.writeAsStringSync(buildSwapScript(relaunch: relaunch));
    await Process.run('chmod', ['+x', script.path]);
    this.log('启动替换脚本：$target ← $newAppPath');

    try {
      await Process.start(
        '/bin/bash',
        [
          script.path,
          (pidOverride ?? pid).toString(),
          newAppPath,
          target,
          log.path
        ],
        mode: ProcessStartMode.detached,
      );
    } catch (e) {
      throw UpdateException('${DeckStrings.current.updateReplaceFailed}: $e');
    }

    // 真更新时才退出：测试里 relaunch=false，进程要继续跑完断言
    if (relaunch) {
      // 给界面一点时间把「正在重启」画出来
      await Future<void>.delayed(exitDelay);
      exit(0);
    }
    // 不重开（测试）时把脚本交回去，便于断言
    return script;
  }

  /// 换包脚本。参数从命令行传：`swap.sh <pid> <新app> <目标app> <日志>`。
  ///
  /// 单独抽出来是因为单测会真的拿临时目录跑一遍，不能只是拼接字符串。
  static String buildSwapScript({
    String openCommand = '/usr/bin/open',
    bool relaunch = true,
  }) {
    final relaunchBlock = relaunch
        ? r'  "$OPEN" -n "$TARGET" >> "$LOG" 2>&1 || echo "打开新版本失败" >> "$LOG"'
        : r'  echo "（测试模式：不重新打开）" >> "$LOG"';
    return '''#!/bin/bash
# 由 Deck Desktop 生成，负责在应用退出后替换 .app 并重新打开。
# 失败时旧包会原样还回去，不会留下半截安装。
set -u
PID="\$1"; NEW="\$2"; TARGET="\$3"; LOG="\$4"
OPEN='$openCommand'

echo "=== \$(date '+%F %T') 开始替换 pid=\$PID" >> "\$LOG"

# 等旧进程退出，最多 30 秒
for _ in \$(seq 1 300); do
  kill -0 "\$PID" 2>/dev/null || break
  sleep 0.1
done
if kill -0 "\$PID" 2>/dev/null; then
  echo "旧进程没有退出，放弃替换" >> "\$LOG"
  exit 1
fi

BACKUP="\${TARGET}.old.\$PID"
rm -rf "\$BACKUP"
if ! mv "\$TARGET" "\$BACKUP" >> "\$LOG" 2>&1; then
  echo "无法移动旧应用（通常是没有写权限，把应用放在 /Applications 再试）" >> "\$LOG"
  exit 2
fi

if ! ditto "\$NEW" "\$TARGET" >> "\$LOG" 2>&1; then
  echo "拷贝新版本失败，回滚" >> "\$LOG"
  rm -rf "\$TARGET"
  mv "\$BACKUP" "\$TARGET"
  exit 3
fi

rm -rf "\$BACKUP"
xattr -dr com.apple.quarantine "\$TARGET" 2>/dev/null || true
rm -rf "\$(dirname "\$NEW")"
echo "替换完成：\$TARGET" >> "\$LOG"
$relaunchBlock
''';
  }
}

/// 文件 sha256（流式读取，dmg 有二十几兆，不整个读进内存）。
Future<String> sha256HexOfFile(File file) async {
  final digest = await sha256.bind(file.openRead()).first;
  return digest.toString();
}
