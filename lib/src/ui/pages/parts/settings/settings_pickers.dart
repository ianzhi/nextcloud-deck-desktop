// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../../settings_view.dart';

/// 三选一的语言开关：跟随系统 / English / 中文。
///
/// 语言名字用自己的语言写（English、中文），不随界面语言变，用户才能认出来。
/// 三选一的分段开关：外观与语言共用。
///
/// 指针是手型，否则 macOS 上完全看不出这是一排可以点的东西。
class _SegmentedChoice<T> extends StatelessWidget {
  const _SegmentedChoice({
    required this.values,
    required this.value,
    required this.iconOf,
    required this.labelOf,
    required this.onChanged,
  });

  final List<T> values;
  final T value;
  final IconData Function(T) iconOf;
  final String Function(BuildContext, T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return DeckSegmented<T>(
      values: values,
      value: value,
      iconOf: iconOf,
      labelOf: labelOf,
      onChanged: onChanged,
      size: DeckSegSize.regular,
      tone: DeckSegTone.accent,
      fill: true,
    );
  }
}

class LanguagePicker extends StatelessWidget {
  const LanguagePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckLanguage value;
  final ValueChanged<DeckLanguage> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SegmentedChoice<DeckLanguage>(
      values: DeckLanguage.values,
      value: value,
      onChanged: onChanged,
      iconOf: (language) => switch (language) {
        DeckLanguage.system => Icons.translate,
        DeckLanguage.en => Icons.language,
        DeckLanguage.zh => Icons.language,
      },
      labelOf: (context, language) => switch (language) {
        DeckLanguage.system => context.s.languageSystem,
        DeckLanguage.en => context.s.languageEnglish,
        DeckLanguage.zh => context.s.languageChinese,
      },
    );
  }
}

/// 列表页内容宽度：定宽居中 / 全宽拉满。
///
/// 只有两项，直接复用分段开关；图标用「居中」和「两端对齐」的排版符号，
/// 一眼能看出是行宽而不是字号。
class ContentWidthPicker extends StatelessWidget {
  const ContentWidthPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckContentWidth value;
  final ValueChanged<DeckContentWidth> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SegmentedChoice<DeckContentWidth>(
      values: DeckContentWidth.values,
      value: value,
      onChanged: onChanged,
      iconOf: (width) => switch (width) {
        DeckContentWidth.fixed => Icons.format_align_center,
        DeckContentWidth.full => Icons.format_align_justify,
      },
      labelOf: (context, width) => switch (width) {
        DeckContentWidth.fixed => context.s.contentWidthFixed,
        DeckContentWidth.full => context.s.contentWidthFull,
      },
    );
  }
}

/// 文字大小：跟随系统 / 小 / 标准 / 大 / 特大。
///
/// 五档用五个逐渐变大的「A」表示，比五个中文标签省地方，也更接近系统设置里
/// 的字号选择；选中项用强调色块标出来。
class TextSizePicker extends StatelessWidget {
  const TextSizePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckTextSize value;
  final ValueChanged<DeckTextSize> onChanged;

  static const _aSize = {
    DeckTextSize.small: 12.0,
    DeckTextSize.standard: 15.0,
    DeckTextSize.large: 18.0,
    DeckTextSize.xlarge: 21.0,
  };

  static String _label(BuildContext context, DeckTextSize size) =>
      switch (size) {
        DeckTextSize.system => context.s.textSizeSystem,
        DeckTextSize.small => context.s.textSizeSmall,
        DeckTextSize.standard => context.s.textSizeStandard,
        DeckTextSize.large => context.s.textSizeLarge,
        DeckTextSize.xlarge => context.s.textSizeXLarge,
      };

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.all(3),
      child: Row(
        children: [
          for (final size in DeckTextSize.values)
            Expanded(
              child: Tooltip(
                message: _label(context, size),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Semantics(
                    selected: size == value,
                    label: _label(context, size),
                    child: GestureDetector(
                      onTap: () => onChanged(size),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        height: 38,
                        decoration: BoxDecoration(
                          color: size == value
                              ? DeckPalette.accent.withValues(alpha: 0.16)
                              : Colors.transparent,
                          borderRadius: DeckRadius.smAll,
                        ),
                        alignment: Alignment.center,
                        child: size == DeckTextSize.system
                            ? Icon(
                                Icons.text_fields,
                                size: 16,
                                color: size == value
                                    ? DeckPalette.accent
                                    : DeckPalette.sub,
                              )
                            : Text(
                                'A',
                                style: TextStyle(
                                  fontSize: _aSize[size]! - 2,
                                  fontWeight: FontWeight.w600,
                                  color: size == value
                                      ? DeckPalette.accent
                                      : DeckPalette.sub,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 外观：跟随系统 / 亮色 / 暗色。
class ThemeModePicker extends StatelessWidget {
  const ThemeModePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckThemeMode value;
  final ValueChanged<DeckThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return _SegmentedChoice<DeckThemeMode>(
      values: DeckThemeMode.values,
      value: value,
      onChanged: onChanged,
      iconOf: (mode) => switch (mode) {
        DeckThemeMode.system => Icons.brightness_auto,
        DeckThemeMode.light => Icons.light_mode_outlined,
        DeckThemeMode.dark => Icons.dark_mode_outlined,
      },
      labelOf: (context, mode) => switch (mode) {
        DeckThemeMode.system => context.s.themeSystem,
        DeckThemeMode.light => context.s.themeLight,
        DeckThemeMode.dark => context.s.themeDark,
      },
    );
  }
}

/// 主题色：六个强调色圆点，选中那个套一圈描边。
///
/// 只换强调色不动底色，所以这里用实色圆点而不是「预览整页」——
/// 用户一眼看到的就是按钮、链接、选中态会变成的那一支颜色。
class AccentPicker extends StatelessWidget {
  const AccentPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final DeckAccent value;
  final ValueChanged<DeckAccent> onChanged;

  static String _label(BuildContext context, DeckAccent accent) =>
      switch (accent) {
        DeckAccent.blue => context.s.accentBlue,
        DeckAccent.teal => context.s.accentTeal,
        DeckAccent.green => context.s.accentGreen,
        DeckAccent.amber => context.s.accentAmber,
        DeckAccent.purple => context.s.accentPurple,
        DeckAccent.pink => context.s.accentPink,
      };

  @override
  Widget build(BuildContext context) {
    return DeckSurface(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final accent in DeckAccent.values)
            Tooltip(
              message: _label(context, accent),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Semantics(
                  selected: accent == value,
                  label: _label(context, accent),
                  button: true,
                  child: GestureDetector(
                    onTap: () => onChanged(accent),
                    behavior: HitTestBehavior.opaque,
                    child: SizedBox(
                      width: 38,
                      height: 38,
                      child: Center(
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: DeckPalette.accentColor(accent,
                                dark: DeckPalette.isDark),
                            shape: BoxShape.circle,
                            border: accent == value
                                ? Border.all(color: DeckPalette.text, width: 2)
                                : null,
                          ),
                          child: accent == value
                              ? Icon(
                                  Icons.check,
                                  size: 15,
                                  color: DeckPalette.isDark
                                      ? Colors.black.withValues(alpha: 0.55)
                                      : Colors.white,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
