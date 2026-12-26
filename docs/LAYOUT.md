# 代码分层

一句话：**先按层分目录，再按业务域分子目录**。同一个目录里只放一类东西，避免 40 个文件摊在 `ui/` 里互相看不见。

```
lib/
  main.dart                 进程入口：窗口、i18n、主题、字号倍率
  src/
    core/                  领域与工具：模型、Deck API 客户端、本地存储、平台判定、更新
    state/                 Riverpod 状态与动作（写操作统一走 DeckActions）
    i18n/                  文案：DeckStrings 抽象 + zh/en 两份实现
    di/                    依赖装配（DeckKernel）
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
| 是 Riverpod provider / 写动作 | `state/` |

## 约定

- **import 一律用 package 绝对路径**：`package:flutter_nc_deck/src/ui/design/components.dart`。文件搬目录时不用改 import，也避免 `'../../'` 的深度混乱。
- 同层内不跨层反向依赖：`design` 不认识 `features`，`features` 不认识 `pages`。
- 新加一个业务域就建一个新目录（`ui/features/<域>/`），不要往 `pages/` 里堆二级组件。
- 颜色、字号、间距、圆角只从 `ui/design/tokens.dart` 与 `theme.dart` 取，具体规则见 `docs/DESIGN.md`。
