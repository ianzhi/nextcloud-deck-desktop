# 代码分层

一句话：**先按层分目录，再按业务域分子目录**。同一个目录里只放一类东西，避免 40 个文件摊在 `ui/` 里互相看不见。

```
lib/
  main.dart                 进程入口：窗口、i18n、主题、字号倍率
  src/
    core/                  领域与工具：模型、Deck API 客户端、本地存储、平台判定、更新
    di/                    依赖装配：DeckKernel（配置 / 本地库 / 客户端 / 迁移的创建与选择）
    providers/             【只放 provider】必须用 package 绝对路径导入
      providers.dart       统一出口（barrel），界面只从这里取
      core.dart            内核、设置、当前账号、client、本地库
      board.dart           看板列表/详情、评论、附件、活动
      cards.dart           筛选条件、负责人名
      my_day.dart          「我的一天」
      notifications.dart   到期提醒、服务端通知、未读评论
      sync.dart            同步控制器与横幅
      account.dart         账号写动作
      actions.dart         DeckActions（全部写操作）
      ui.dart              面板视图、选中、请求令牌这些纯界面状态
    state/                 【控制器与服务本体】保存状态、执行副作用、持有 StateNotifier 的类
      deck_actions.dart    DeckActions（写操作统一走它）
      sync_controller.dart SyncState + SyncController
      account_actions.dart AccountActions
      due_reminder_service.dart / server_notification_service.dart
      card_filters.dart    CardFilters 值对象
      login_controller.dart / conflicts.dart / updater_state.dart / notification_inbox_state.dart
    i18n/                  文案：DeckStrings 抽象 + zh/en 两份实现
    window/                原生窗口壳（标题栏、托盘）
    ui/
      design/              【纯样式】设计令牌 + 通用可视组件，不含任何业务字段
        tokens.dart        DeckType / DeckSpace / DeckRadius / DeckSize / DeckText
        theme.dart         DeckPalette 调色板 + ThemeData
        components.dart    DeckButton / DeckField / DeckSurface / DeckRow / DeckGroup /
                           DeckPageHeader / DeckPaneHeader / DeckHairline / DeckSegmented …
      widgets/             【通用交互件】无业务含义，哪层都能用
        widgets.dart       IconBtn / DueChip / EmptyHint / PrimaryButton …
        dialogs.dart       promptText / confirm 这类通用弹层
        avatar.dart  unread_badge.dart  mobile_title_bar.dart  mobile_tabs.dart
      features/            【业务组件】带 Deck 业务语义，由页面拼装
        board/             board_filters / board_menu / board_settings /
                           due_view / timeline_view / quick_add / sidebar
        card/              card_detail / attachment_preview / attachment_source / files_picker
        account/           login_panel（登录表单本体）/ add_account_dialog
        search/            search_sheet
        sync/              conflict_dialog
      pages/               【页面级】只做布局与路由，逻辑交给 state 与 features
        app_shell          board_view        board_trash_view
        my_day_view        notifications_view settings_view
        login_view         me_view            third_party_page
        feedback_page      notifications_settings_page
      util/                【工具库】与界面无关的小工具
        responsive.dart    断点判断（isCompactWidth 等）
```

## 判断规则

| 你手上这个文件… | 放哪 |
| --- | --- |
| 只是画一个控件，不认识 Board / Card / Account | `ui/design` 或 `ui/widgets` |
| 认识 Deck 的业务对象（看板、卡片、账号、通知） | `ui/features/<域>/` |
| 是一个「页」或「右栏面板」，负责布局与导航 | `ui/pages/` |
| 是纯函数工具，和 widget 无关 | `ui/util` 或 `core/` |
| 是网络、存储、平台能力 | `core/` |
| 是 Riverpod provider（`final xxxProvider = …`） | `providers/<域>.dart` |
| 是保住状态、跑副作用、持 `StateNotifier` 的类 | `state/` |
| 只负责「谁依赖谁」的装配，无业务分支 | `di/` |

## 约定

- **import 一律用 package 绝对路径**：`package:flutter_nc_deck/src/ui/design/components.dart`。文件搬目录时不用改 import，也避免 `'../../'` 的深度混乱。
- **provider 文件里不写 `class`**：一个文件只有 `final xxxProvider = …` 与它的文档注释；类和它的状态机放 `state/`，provider 只负责把它们接进容器。
- **`state/` 不写 provider**：控制器只管自己的状态与副作用，需要别的 provider 就从 `providers/providers.dart` 取。
- `providers/` 与 `state/` 之间是「提供者认业务类」的单向依赖；业务类反过来读别的提供者时走 barrel，允许 Dart 的循环导入。
- 同层内不跨层反向依赖：`design` 不认识 `features`，`features` 不认识 `pages`。
- 新加一个业务域就建一个新目录（`ui/features/<域>/`），不要往 `pages/` 里堆二级组件。
- 颜色、字号、间距、圆角只从 `ui/design/tokens.dart` 与 `theme.dart` 取，具体规则见 `docs/DESIGN.md`。
