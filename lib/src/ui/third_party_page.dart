// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart' show LicenseEntry, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:url_launcher/url_launcher.dart';

import '../core/third_party.dart';
import '../i18n/strings_scope.dart';
import 'design/components.dart';
import 'design/tokens.dart';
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

/// 这些包对应的许可条文；一个包可能对应多条（不同版本/贡献者分开写）。
Future<List<LicenseEntry>> licensesFor(String package) async {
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
class PackageLicensePage extends StatelessWidget {
  const PackageLicensePage({super.key, required this.package});

  final ThirdPartyPackage package;

  @override
  Widget build(BuildContext context) {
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
              future: licensesFor(package.name),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  // 出错和还没有内容一样：如实说没有文本，不要一直转圈。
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
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  child: _LicenseBody(entries: entries),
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
class LicensesPage extends StatelessWidget {
  const LicensesPage({super.key});

  /// 本应用的协议原文：作为资源一起打进包里，和 NOTICES 一样不依赖网络。
  static Future<String> appLicenseText() =>
      rootBundle.loadString('assets/licenses/AGPL-3.0.txt');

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
            child: FutureBuilder<(String, List<LicenseEntry>)>(
              future: _licensesAndOwn(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                }
                final (own, entries) = snapshot.data!;
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _LicenseHeading(title: 'Deck Desktop · AGPL-3.0'),
                      const SizedBox(height: 6),
                      _MonoText(text: own),
                      const SizedBox(height: 22),
                      _LicenseBody(entries: entries),
                    ],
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

Future<(String, List<LicenseEntry>)> _licensesAndOwn() async {
  final own = await LicensesPage.appLicenseText();
  final entries = await loadLicenses();
  return (own, entries);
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

class _LicenseBody extends StatelessWidget {
  const _LicenseBody({required this.entries});

  final List<LicenseEntry> entries;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < entries.length; i++) ...[
          if (i > 0) const SizedBox(height: 18),
          _LicenseHeading(title: entries[i].packages.join(', ')),
          const SizedBox(height: 6),
          for (final paragraph in entries[i].paragraphs)
            _MonoText(text: paragraph.text, indent: paragraph.indent * 8),
        ],
      ],
    );
  }
}
