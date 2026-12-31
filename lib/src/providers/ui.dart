// SPDX-FileCopyrightText: 2026 Ian Zhi
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 「我的一天」页面是否已经打开过。没打开过就不挂它，省掉启动时的跨看板拉取。
final myDayMountedProvider = StateProvider<bool>((ref) => false);

/// 通知页有没有被打开过：没打开就不挂那一页，窄屏上免得两页的标题栏叠在一起。
final notificationsMountedProvider = StateProvider<bool>((ref) => false);

/// 回收站页有没有被打开过：和通知一样，没打开就不挂，省掉一次多余的拉取。
final boardTrashMountedProvider = StateProvider<bool>((ref) => false);

/// 桌面（宽屏）右栏里已经打开过的面板。
///
/// 桌面以前是 `switch (view)` 每换一页就新建实例、离开即销毁，切回看板要
/// 重走一遍首屏（实测 76~180ms），滚动位置和正在编辑的卡片也跟着丢。
/// 现在跟窄屏一个规矩：**点过才挂，挂上就一直留着**，切页只是把它藏起来，
/// 回到看板不再重建。
final openedPanelsProvider =
    StateProvider<Set<PanelView>>((ref) => const {PanelView.board});

/// 全局横幅提示（连接失败、冲突等）。
final panelErrorProvider = StateProvider<String?>((ref) => null);

/// 本地数据在启动时留下的提示（迁移警告、数据版本比应用新等）。
/// 由 main 在跑完迁移后写入，用户关掉就不再出现。
final dataNoticeProvider = StateProvider<String?>((ref) => null);

/// 批量操作模式：非空表示正在多选，集合里是卡片 id。
/// 放在 provider 里而不是页面 state，切到别的标签再回来选中状态还在。
///
/// 注意：按产品决策，切换看板或离开看板面板时会由界面层清空（不跨板、
/// 不跨页面保留）；同一块板内切换到期/时间线视图模式时保留。
final selectedCardsProvider = StateProvider<Set<int>>((ref) => const {});

/// Shift 连选的锚点：最近一次普通/修饰键点选的卡片 id。
final selectionAnchorProvider = StateProvider<int?>((ref) => null);

/// 请求打开搜索面板：托盘菜单没有 BuildContext，只能往这里放一个自增令牌，
/// 界面侧监听到变化就弹面板。
final searchRequestProvider = StateProvider<int>((ref) => 0);

/// 请求打开「快速新建卡片」：托盘菜单同样拿不到 BuildContext。
final quickAddRequestProvider = StateProvider<int>((ref) => 0);

/// 账号切换菜单里点「添加账号…」时置 true，账号页看到后直接把登录表单展开。
final addAccountRequestProvider = StateProvider<bool>((ref) => false);

/// 右侧面板显示什么：看板、「我的一天」、通知、回收站、设置，
/// 以及从设置「关于」里进去的许可协议与第三方组件两个二级面板。
enum PanelView {
  board,
  myDay,
  notifications,
  trash,
  settings,
  licenses,
  thirdParty,

  /// 设置 →「查看日志」进的二级面板。
  logs,

  /// 设置 →「账号」→ 个人资料进的二级面板。
  profile,

  /// 番茄钟（桌面侧栏 / 手机「我的」/ 托盘进入）。
  pomodoro
}

final panelViewProvider = StateProvider<PanelView>((ref) => PanelView.board);

/// 窄屏（手机）下左侧看板列表是抽屉：点汉堡按钮打开，选完看板自动收起。
/// 宽屏上这个值不起作用，侧栏一直显示。
final sidebarDrawerProvider = StateProvider<bool>((ref) => false);

/// 看板的两种看法：列视图（原来的看板）与到期视图（按时限归组）。
enum BoardViewMode { columns, due, timeline }

final boardViewModeProvider =
    StateProvider<BoardViewMode>((ref) => BoardViewMode.columns);

/// 到期这一维的筛法。单选才符合「我只看逾期的」这种心态，
/// 多选会互相吞掉（逾期 + 本周内 = 本周内）。
enum DueFilter { any, overdue, today, thisWeek, none }
