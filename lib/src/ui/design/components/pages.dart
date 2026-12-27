// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

part of '../components.dart';

/// 宽屏限宽容器：可用宽度超过上限时把内容夹到上限并居中。
///
/// 桌面上窗口可能 1400 宽，列表行被拉成一整条会非常难读（眼睛从左边扫到
/// 最右边才找到尾部的日期）。所以列表页和它的页头统一套这层限宽，超出的
/// 宽度变成左右留白；手机上宽度本来就不足上限，原样返回。
///
/// 上限来自设置里的「内容宽度」：定宽 = [defaultMax] 居中，全宽 = 不夹。
/// 这样列表页自己不用关心设置项存在与否，改设置后所有列表页一起重排。
///
/// 注意：这里用父级给的约束（也就是主区实际可用宽度），不要用
/// `MediaQuery.sizeOf`——那个是整窗宽度，含侧栏，会让居中的位置整体偏右。
class DeckPageWidth extends ConsumerWidget {
  const DeckPageWidth({super.key, required this.child, this.maxWidth});

  /// 定宽模式下正文的最大宽度。行再宽，目光横跳距离就受不了了。
  static const double defaultMax = 760;

  final Widget child;

  /// 显式指定上限（不受设置影响）；null 表示按设置走。
  final double? maxWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final limit = maxWidth ??
        (ref.watch(settingsProvider).valueOrNull?.contentWidth ==
                DeckContentWidth.full
            ? null
            : defaultMax);
    if (limit == null) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= limit) return child;
        // 只夹宽度，不碰高度：页头（Row）要按自身高度排版，
        // 列表则从父级拿到有界高度、自己撑满。
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(width: limit, child: child),
        );
      },
    );
  }
}


/// 二级面板的页头：一条「返回 ← 标题 / 副标题」的横带 + 一条分割线。
///
/// 桌面端进二级页不整页顶掉侧栏，也不弹一个盖住内容的对话框：右栏换内容，
/// 页头给一条明确的返回。移动端另有系统返回手势，所以那边不用它。
class DeckPaneHeader extends StatelessWidget {
  const DeckPaneHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing,
    this.padding = const EdgeInsets.only(bottom: DeckSpace.lg),
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (onBack != null) ...[
                // 自带一个 24 的图标按钮：design 层的组件不该反过来依赖 widgets.dart。
                Tooltip(
                  message: context.s.back,
                  child: MouseRegion(
                    cursor: DeckCursor.click,
                    child: InkWell(
                      onTap: onBack,
                      borderRadius: DeckRadius.smAll,
                      child: SizedBox(
                        width: DeckSize.iconBtnTight,
                        height: DeckSize.iconBtnTight,
                        child: Icon(Icons.arrow_back,
                            size: 16, color: DeckPalette.sub),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: DeckSpace.xs),
              ],
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: DeckType.headline,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                    color: DeckPalette.text,
                  ),
                ),
              ),
              if (sub != null) ...[
                const SizedBox(width: DeckSpace.md),
                Expanded(
                  child: Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: DeckType.caption,
                      color: DeckPalette.faint,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: DeckSpace.md),
          DeckHairline(color: DeckPalette.border),
        ],
      ),
    );
  }
}


/// 右侧内容区的一级页头（设计稿 01 帧的 `.head`）。
///
/// 看板、我的一天、通知、回收站共用这一个：
/// 56 高、不铺底色（跟页面同底）、标题 15 w700 和它下面一行 10 号说明组成
/// 两行标题块，右侧整组动作贴右，底下一条 `border` 分割线。
///
/// 以前这四页各写一套（13 号和 15 号两种字号、有没有图标各一套、看板那套还
/// 多铺了一层 surface 底），切页时页头会跳一下、底色也会闪。
class DeckPageHeader extends StatelessWidget {
  const DeckPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.padding = const EdgeInsets.fromLTRB(DeckSpace.section, 0, 18, 0),
    this.showBorder = true,
    this.height = DeckSize.boardHeader,
  });

  final String title;

  /// 标题下面那一行说明（看板是「5 列 · 21 张卡片」，别的页可以不传）。
  final String? subtitle;

  /// 标题前面的东西：看板是 10 的看板色点，列表页是 16 的 accent 图标。
  final Widget? leading;

  /// 右侧动作，整组贴右、彼此间距 6。
  final List<Widget> actions;

  final EdgeInsetsGeometry padding;

  /// 底下的分割线：宽度受 `DeckPageWidth` 限制时由外层自己画，这里关掉。
  final bool showBorder;

  final double height;

  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    return SizedBox(
      height: height,
      child: Column(
        children: [
          Expanded(
            child: Padding(
              padding: padding,
              child: Row(
                children: [
                  if (leading != null) ...[
                    leading!,
                    const SizedBox(width: DeckSpace.xl),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: DeckType.title,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                            color: DeckPalette.text,
                          ),
                        ),
                        if (sub != null)
                          Text(
                            sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: DeckType.micro,
                              color: DeckPalette.faint,
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (final action in actions) ...[
                    const SizedBox(width: DeckSpace.sm),
                    action,
                  ],
                ],
              ),
            ),
          ),
          if (showBorder) DeckHairline(color: DeckPalette.border),
        ],
      ),
    );
  }
}

/// 弹窗宽度三档。设计稿 11 帧：宽度是「类型」的属性，不是每个弹窗自己挑的数字。
enum DeckDialogWidth {
  /// 确认、危险确认、单行输入。
  sm(380),

  /// 单选/多选列表、表单、搜索。
  md(460),

  /// 内容型：附件预览、卡片详情、冲突列表。
  lg(720);

  const DeckDialogWidth(this.maxWidth);

  final double maxWidth;
}
