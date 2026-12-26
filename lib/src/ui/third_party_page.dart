// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart' show LicenseEntry, LicenseRegistry;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:url_launcher/url_launcher.dart';

import '../core/third_party.dart';
import '../i18n/strings_scope.dart';
import 'design/components.dart';
import 'mobile_title_bar.dart';
import 'theme.dart';
import 'widgets.dart';

/// 许可文本只从 flutter 打进包里的 NOTICES 取，不联网。
///
/// 走一次就把整份读完缓存住：LicenseRegistry 是个流，列表滚一次读一次太浪费。
Future<List<LicenseEntry>>? _allLicenses;

/// 测试里替换取条文的来源：测试环境没有 NOTICES，真去读 LicenseRegistry 会一直等。
@visibleForTesting
List<LicenseEntry> Function()? debugLicenseEntries;

Future<List<LicenseEntry>> loadLicenses() {
  final fake = debugLicenseEntries;
  if (fake != null) return Future.value(fake());
  return _allLicenses ??= () async {
    final entries = <LicenseEntry>[];
    try {
      await for (final entry in LicenseRegistry.licenses) {
        entries.add(entry);
      }
    } catch (_) {
      // NOTICES 读不出来就当没有：页面给「没有许可文本」的提示，比转圈强。
      return entries;
    }
    return entries;
  }();
}

/// 单包的条文按名字缓存：NOTICES 有几百条，每次 rebuild 都全表扫一遍没必要。
final Map<String, List<LicenseEntry>> _licensesByPackage = {};

/// 这些包对应的许可条文；一个包可能对应多条（不同版本/贡献者分开写）。
Future<List<LicenseEntry>> licensesFor(String package) async {
  // 测试会换掉条文来源，这时不能走缓存，否则拿到上一条用例的数据。
  if (debugLicenseEntries != null) return _filterLicenses(package);
  final cached = _licensesByPackage[package];
  if (cached != null) return cached;
  final result = await _filterLicenses(package);
  _licensesByPackage[package] = result;
  return result;
}

Future<List<LicenseEntry>> _filterLicenses(String package) async {
  final all = await loadLicenses();
  return all
      .where((entry) => entry.packages.contains(package))
      .toList(growable: false);
}

/// 第三方组件列表：名字、版本、协议简称，点进去看原文。
class ThirdPartyPage extends StatelessWidget {
  const ThirdPartyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: Column(
        children: [
          MobileTitleBar(
            title: context.s.thirdPartyLabel,
            subtitle: context.s.thirdPartyCount(thirdPartyPackages.length),
            leading: TitleBarAction(
              icon: Icons.arrow_back,
              tooltip: context.s.back,
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 22),
              itemCount: thirdPartyPackages.length + 1,
              separatorBuilder: (_, index) => index == 0
                  ? const SizedBox.shrink()
                  : Divider(height: 1, color: DeckPalette.border),
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
                    child: Text(
                      context.s.thirdPartyIntro,
                      style: TextStyle(
                        fontSize: DeckType.caption,
                        height: DeckType.line,
                        color: DeckPalette.faint,
                      ),
                    ),
                  );
                }
                return _PackageRow(pkg: thirdPartyPackages[index - 1]);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PackageRow extends StatelessWidget {
  const _PackageRow({required this.pkg});

  final ThirdPartyPackage pkg;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: DeckCursor.click,
      onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => PackageLicensePage(package: pkg),
      )),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    pkg.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.label,
                      fontWeight: FontWeight.w600,
                      color: DeckPalette.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'v${pkg.version}',
                    style: TextStyle(
                      fontSize: DeckType.micro,
                      color: DeckPalette.faint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (pkg.license.isNotEmpty)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: DeckPalette.surfaceHi,
                  borderRadius: DeckRadius.xsAll,
                ),
                child: Text(
                  pkg.license,
                  style: TextStyle(
                    fontSize: DeckType.micro,
                    color: DeckPalette.sub,
                  ),
                ),
              ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 18, color: DeckPalette.faint),
          ],
        ),
      ),
    );
  }
}

/// 单个组件的许可原文 + 仓库地址。
///
/// 是个 StatefulWidget：条文只在 initState 里查一次。放在 build 里调
/// `FutureBuilder(future: ...)` 会让每次 rebuild 都重新查一遍。
class PackageLicensePage extends StatefulWidget {
  const PackageLicensePage({super.key, required this.package});

  final ThirdPartyPackage package;

  @override
  State<PackageLicensePage> createState() => _PackageLicensePageState();
}

class _PackageLicensePageState extends State<PackageLicensePage> {
  late final Future<List<LicenseEntry>> _entries =
      licensesFor(widget.package.name);

  @override
  Widget build(BuildContext context) {
    final package = widget.package;
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: Column(
        children: [
          MobileTitleBar(
            title: package.name,
            subtitle: package.license.isEmpty
                ? 'v${package.version}'
                : 'v${package.version} · ${package.license}',
            leading: TitleBarAction(
              icon: Icons.arrow_back,
              tooltip: context.s.back,
              onTap: () => Navigator.of(context).maybePop(),
            ),
            actions: [
              if (package.url.isNotEmpty)
                TitleBarAction(
                  icon: Icons.open_in_new,
                  tooltip: context.s.openRepo,
                  onTap: () => launchUrl(
                    Uri.parse(package.url),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
            ],
          ),
          // 仓库地址不依赖 NOTICES，先摆出来，别让人盯着转圈等许可文本。
          if (package.url.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: DeckSurface(
                radius: DeckRadius.md,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                onTap: () => launchUrl(
                  Uri.parse(package.url),
                  mode: LaunchMode.externalApplication,
                ),
                child: Row(
                  children: [
                    Icon(Icons.link, size: 15, color: DeckPalette.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        package.url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: DeckType.caption,
                          color: DeckPalette.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: FutureBuilder<List<LicenseEntry>>(
              future: _entries,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  if (!snapshot.hasError) {
                    return const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    );
                  }
                  return EmptyHint(
                    icon: Icons.description_outlined,
                    title: context.s.noLicenseText,
                  );
                }
                final entries = snapshot.data!;
                if (entries.isEmpty) {
                  return EmptyHint(
                    icon: Icons.description_outlined,
                    title: context.s.noLicenseText,
                  );
                }
                // 懒构建：一条条文可能有几十段，全部一次性 layout 会明显卡一下。
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  itemCount: entries.length,
                  itemBuilder: (context, index) => _LicenseEntryBlock(
                    entry: entries[index],
                    first: index == 0,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 应用自身的协议 + 所有随包分发的许可条文，全部是包内文件，断网也能看。
///
/// 性能要点（这页曾经点开要卡好几秒）：
/// 1. 自己那份 AGPL 在 assets 里，先读出来先显示，不等 NOTICES；
/// 2. NOTICES 是流，来一批追加一批，不攒齐了再一次性 layout；
/// 3. 正文按段落切成小片，用 sliver 懒构建，只渲染看得见的那几屏。
class LicensesPage extends StatefulWidget {
  const LicensesPage({super.key});

  /// 本应用的协议原文：作为资源一起打进包里，和 NOTICES 一样不依赖网络。
  static Future<String> appLicenseText() =>
      rootBundle.loadString('assets/licenses/AGPL-3.0.txt');

  @override
  State<LicensesPage> createState() => _LicensesPageState();
}

class _LicensesPageState extends State<LicensesPage> {
  static const int _chunkChars = 1400;

  List<String> _ownChunks = const [];
  final List<LicenseEntry> _entries = [];
  var _loadingEntries = true;
  var _unsent = 0;
  StreamSubscription<LicenseEntry>? _sub;

  @override
  void initState() {
    super.initState();
    _loadOwnLicense();
    _listenNotices();
  }

  Future<void> _loadOwnLicense() async {
    try {
      final text = await LicensesPage.appLicenseText();
      if (!mounted) return;
      setState(() => _ownChunks = _splitChunks(text));
    } catch (_) {
      // 资源读不出来就只显示各包的条文，不阻塞整页。
    }
  }

  void _listenNotices() {
    final fake = debugLicenseEntries;
    final Stream<LicenseEntry> stream = fake != null
        ? Stream<LicenseEntry>.fromIterable(fake())
        : LicenseRegistry.licenses;
    void finish() {
      if (!mounted) return;
      setState(() => _loadingEntries = false);
    }

    _sub = stream.listen(
      (entry) {
        _entries.add(entry);
        // 每十几条刷一次，避免一条一帧把主线程刷爆。
        if (++_unsent >= 12 && mounted) {
          _unsent = 0;
          setState(() {});
        }
      },
      onError: (_) => finish(),
      onDone: finish,
      cancelOnError: false,
    );
  }

  /// 把长文按空行切段，再合并成约 1400 字一片：片太多会多几帧，太大会卡一帧。
  static List<String> _splitChunks(String text) {
    final out = <String>[];
    final buffer = StringBuffer();
    for (final paragraph in text.split(RegExp(r'\n\s*\n'))) {
      if (paragraph.trim().isEmpty) continue;
      if (buffer.length + paragraph.length > _chunkChars &&
          buffer.isNotEmpty) {
        out.add(buffer.toString());
        buffer.clear();
      }
      if (buffer.isNotEmpty) buffer.write('\n\n');
      buffer.write(paragraph);
    }
    if (buffer.isNotEmpty) out.add(buffer.toString());
    return out;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: Column(
        children: [
          MobileTitleBar(
            title: context.s.licenseLabel,
            subtitle: context.s.licenseLocalHint,
            leading: TitleBarAction(
              icon: Icons.arrow_back,
              tooltip: context.s.back,
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: _LicenseHeading(title: 'Deck Desktop · AGPL-3.0'),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 22),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _MonoText(text: _ownChunks[index]),
                      ),
                      childCount: _ownChunks.length,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => _LicenseEntryBlock(
                        entry: _entries[index],
                        first: index == 0,
                      ),
                      childCount: _entries.length,
                    ),
                  ),
                ),
                if (_loadingEntries)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 18),
                      child: Center(
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    ),
                  )
                else
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LicenseHeading extends StatelessWidget {
  const _LicenseHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: DeckType.caption,
        fontWeight: FontWeight.w700,
        color: DeckPalette.sub,
      ),
    );
  }
}

class _MonoText extends StatelessWidget {
  const _MonoText({required this.text, this.indent = 0});

  final String text;
  final double indent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: Text(
        text,
        style: TextStyle(
          fontSize: DeckType.caption,
          height: DeckType.line,
          fontFamily: 'Menlo',
          fontFamilyFallback: const ['monospace'],
          color: DeckPalette.text,
        ),
      ),
    );
  }
}

/// 一条许可证条文：包名标题 + 若干段落。
class _LicenseEntryBlock extends StatelessWidget {
  const _LicenseEntryBlock({required this.entry, required this.first});

  final LicenseEntry entry;
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LicenseHeading(title: entry.packages.join(', ')),
          const SizedBox(height: 6),
          for (final paragraph in entry.paragraphs)
            _MonoText(text: paragraph.text, indent: paragraph.indent * 8),
        ],
      ),
    );
  }
}
