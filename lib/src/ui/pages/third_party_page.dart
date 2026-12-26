// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:flutter_nc_deck/src/core/third_party.dart';
import 'package:flutter_nc_deck/src/i18n/strings_scope.dart';
import 'package:flutter_nc_deck/src/ui/design/components.dart';
import 'package:flutter_nc_deck/src/ui/design/theme.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_title_bar.dart';
import 'package:flutter_nc_deck/src/ui/widgets/widgets.dart';
import 'package:flutter/foundation.dart' show LicenseEntry, LicenseRegistry;
import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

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
  const ThirdPartyPage({super.key, this.embedded = false, this.onBack});

  /// 桌面端：右栏内嵌，不自己套 Scaffold，页头给一条返回。
  final bool embedded;

  /// 内嵌时的返回动作（通常是切回设置页）。
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) =>
      _ThirdPartyPageBody(embedded: embedded, onBack: onBack);
}

class _ThirdPartyPageBody extends StatefulWidget {
  const _ThirdPartyPageBody({required this.embedded, this.onBack});

  final bool embedded;
  final VoidCallback? onBack;

  @override
  State<_ThirdPartyPageBody> createState() => _ThirdPartyPageState();
}

class _ThirdPartyPageState extends State<_ThirdPartyPageBody> {
  ThirdPartyPackage? _selected;

  void _open(ThirdPartyPackage pkg) => setState(() => _selected = pkg);

  @override
  Widget build(BuildContext context) {
    final embedded = widget.embedded;
    final selected = _selected;
    // 桌面端在右栏里一路换内容：列表 → 单包条文，不再 push 新路由。
    if (embedded && selected != null) {
      return PackageLicensePage(
        package: selected,
        embedded: true,
        onBack: () => setState(() => _selected = null),
      );
    }
    final list = ListView.separated(
      padding: embedded
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(14, 12, 14, 22),
      itemCount: thirdPartyPackages.length + 1,
      separatorBuilder: (_, index) =>
          index == 0 ? const SizedBox.shrink() : const DeckHairline(),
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
        return _PackageRow(
            pkg: thirdPartyPackages[index - 1], embedded: embedded);
      },
    );

    if (embedded) {
      return SingleChildScrollView(
        padding: DeckSpace.page,
        child: DeckPageWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DeckPaneHeader(
                title: context.s.thirdPartyLabel,
                subtitle: context.s.thirdPartyCount(thirdPartyPackages.length),
                onBack: widget.onBack,
              ),
              // 列表已经是滚动的，内嵌时换成不滚的列（外层负责滚）。
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                itemCount: thirdPartyPackages.length + 1,
                separatorBuilder: (_, index) =>
                    index == 0 ? const SizedBox.shrink() : const DeckHairline(),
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
                  return _PackageRow(
                      pkg: thirdPartyPackages[index - 1], embedded: true);
                },
              ),
            ],
          ),
        ),
      );
    }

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
          Expanded(child: list),
        ],
      ),
    );
  }
}

class _PackageRow extends StatelessWidget {
  const _PackageRow({required this.pkg, this.embedded = false});

  final ThirdPartyPackage pkg;

  /// 桌面端：不 push 路由（会顶掉整个窗口），交给父级在右栏里换内容。
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      mouseCursor: DeckCursor.click,
      onTap: () {
        if (embedded) {
          // 往上找 ThirdPartyPage 的内嵌状态，由它切成单包页面。
          context.findAncestorStateOfType<_ThirdPartyPageState>()?._open(pkg);
          return;
        }
        Navigator.of(context).push<void>(MaterialPageRoute(
          builder: (_) => PackageLicensePage(package: pkg),
        ));
      },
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
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
  const PackageLicensePage({
    super.key,
    required this.package,
    this.embedded = false,
    this.onBack,
  });

  final ThirdPartyPackage package;

  /// 桌面端内嵌：不套 Scaffold，页头换 `DeckPaneHeader`。
  final bool embedded;
  final VoidCallback? onBack;

  @override
  State<PackageLicensePage> createState() => _PackageLicensePageState();
}

class _PackageLicensePageState extends State<PackageLicensePage> {
  late final Future<List<LicenseEntry>> _entries =
      licensesFor(widget.package.name);

  @override
  Widget build(BuildContext context) {
    final package = widget.package;
    final sub = package.license.isEmpty
        ? 'v${package.version}'
        : 'v${package.version} · ${package.license}';

    // 仓库地址不依赖 NOTICES，先摆出来，别让人盯着转圈等许可文本。
    final repoCard = package.url.isEmpty
        ? null
        : DeckSurface(
            radius: DeckRadius.md,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
          );

    final body = <Widget>[
      if (repoCard != null)
        Padding(
          padding: widget.embedded
              ? const EdgeInsets.only(bottom: DeckSpace.lg)
              : const EdgeInsets.fromLTRB(
                  DeckSpace.xxl, DeckSpace.xl, DeckSpace.xxl, 0),
          child: repoCard,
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
              padding: widget.embedded
                  ? const EdgeInsets.only(bottom: DeckSpace.section)
                  : const EdgeInsets.fromLTRB(DeckSpace.xxl, DeckSpace.xl,
                      DeckSpace.xxl, DeckSpace.section),
              itemCount: entries.length,
              itemBuilder: (context, index) => _LicenseEntryBlock(
                entry: entries[index],
                first: index == 0,
              ),
            );
          },
        ),
      ),
    ];

    if (widget.embedded) {
      return Padding(
        padding: DeckSpace.page,
        child: DeckPageWidth(
          child: Column(
            children: [
              DeckPaneHeader(
                title: package.name,
                subtitle: sub,
                onBack: widget.onBack,
                trailing: package.url.isEmpty
                    ? null
                    : Tooltip(
                        message: context.s.openRepo,
                        child: MouseRegion(
                          cursor: DeckCursor.click,
                          child: InkWell(
                            onTap: () => launchUrl(
                              Uri.parse(package.url),
                              mode: LaunchMode.externalApplication,
                            ),
                            borderRadius: DeckRadius.smAll,
                            child: SizedBox(
                              width: DeckSize.iconBtnTight,
                              height: DeckSize.iconBtnTight,
                              child: Icon(Icons.open_in_new,
                                  size: 15, color: DeckPalette.sub),
                            ),
                          ),
                        ),
                      ),
              ),
              ...body,
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: DeckPalette.bg,
      body: Column(
        children: [
          MobileTitleBar(
            title: package.name,
            subtitle: sub,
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
          ...body,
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
  const LicensesPage({super.key, this.embedded = false, this.onBack});

  /// 桌面端内嵌：不套 Scaffold，页头换 `DeckPaneHeader`。
  final bool embedded;
  final VoidCallback? onBack;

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
      if (buffer.length + paragraph.length > _chunkChars && buffer.isNotEmpty) {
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
    final scroll = CustomScrollView(
      slivers: [
        const SliverPadding(
          padding: EdgeInsets.fromLTRB(
              DeckSpace.xxl, DeckSpace.xl, DeckSpace.xxl, 0),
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
    );

    if (widget.embedded) {
      return Column(
        children: [
          Padding(
            padding: DeckSpace.page,
            child: DeckPageWidth(
              child: DeckPaneHeader(
                title: context.s.licenseLabel,
                subtitle: context.s.licenseLocalHint,
                onBack: widget.onBack,
                padding: EdgeInsets.zero,
              ),
            ),
          ),
          Expanded(child: scroll),
        ],
      );
    }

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
          Expanded(child: scroll),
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
