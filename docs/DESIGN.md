# 界面设计规范

适用范围：`lib/src/ui/` 下所有视图（目录分层见 `docs/LAYOUT.md`）。目标是一句话——**视图只表达结构，所有数值来自令牌与组件**。

新增页面、改样式、做新行样式之前先读本页；和这里冲突的实现即为待修项，不要以「页面自己看着还行」为理由另起一套。

---

## 1. 唯一的数值来源

| 类别 | 真源 | 说明 |
| --- | --- | --- |
| 颜色 | `lib/src/ui/design/theme.dart` → `DeckPalette` | 亮/暗两套语义色（`bg`/`surface`/`surfaceHi`/`border`/`text`/`sub`/`faint`/`accent`/`ok`/`danger`），强调色 5 种。语义色随主题切换，禁止直接写 `Color(0xFF…)` |
| 字号 | `design/tokens.dart` → `DeckType` / `DeckText` | 六档字号 + 行高；取样式统一 `DeckText.xxx(color:)` |
| 间距 | `DeckSpace` | 只有 2 / 4 / 6 / 8 / 10 / 12 / 16 / 26 八个值；页面级组合见 `listPage` / `panelPage` / `sectionHeader` / `row` |
| 控件尺寸 | `DeckSize` | 标题栏 32、侧栏 236 / 图标条 56、搜索 32、导航行 34（看板行同高）、列表行 32、图标按钮 24 / 28、面板开关 24 |
| 圆角 | `DeckRadius` | 4 / 6 / 8 / 10 / 20，四档 + 大容器一档 |
| 阴影 | `DeckShadow` | 只有 `card`、`floating` 两种，且只给真正浮起的元素 |
| 动效 | `DeckDuration` | `fast` 120ms、`normal` 180ms |

**禁止**：`fontSize: 14`、`EdgeInsets.all(7)`、`BorderRadius.circular(13)`、`Color(0xFF2A2A33)` 这类就地手写的数值。历史遗留见到就顺手收进令牌，不要复制到新代码里。

## 1.5 整体风格（设计稿 `desktop-shell-design.html` 的口径）

一句话：**中性灰阶打底，只有一个强调色，靠层级与留白而不是靠装饰。**

| 维度 | 约定 |
| --- | --- |
| 底色三层 | 窗口/内容 `bg` → 面板与侧栏 `surface` → 悬停/输入框 `surfaceHi`；描边一律 `border` 1px，不用阴影堆层级 |
| 强调色 | 全局只有一个 `accent`，只给选中态、主操作、选中看板色点；`ok`/`warn`/`danger` 只表达状态 |
| 标题层级 | 页标题 20/w700（设置、引导）→ 页头标题 15/w700（看板、通知、我的一天这类工具栏标题）→ 分区标题 13/w600（设置里「同步」「账号」这类分组名）→ 行标题 13/w600 → 正文 12.5 → 辅助 11.5 → 元信息 10。粗体只出现在前四档 |
| 控件尺寸 | 全部取 `DeckSize`，同一类控件在所有页面同高：搜索 32、导航行 34、列表行 32、图标按钮 24 或 28 |
| 圆角 | 小控件 4/6、行与按钮 8、卡片面板 8–10、胶囊 20；同一层级的圆角必须一致 |
| 留白 | 4 的倍数；页面 36/26，侧栏内 10–12，卡片 12 |
| 图标 | 线性 1.8–2 描边（Material outlined），尺寸 14/15 用于行内、16/17 用于导航；不用彩色或填充图标表达普通状态 |

## 1.6 窗口骨架（桌面）

窗口外壳由系统绘制，**应用不画假标题栏**：

| 部件 | 规格 |
| --- | --- |
| 系统标题栏 | 原生。macOS 高度 32、左上红黄绿；底色跟主题走（`shell.applyTheme`），不吃系统半透明 |
| 标题文案 | `应用名 · 看板名 · N 张卡片`，13/w600、`text` 色、**贴红绿灯左对齐**（系统行为，不做居中），过长由系统截断 |
| 侧栏 | 展开 236（`DeckSize.sidebar`），收起 56（`DeckSize.sidebarRail`）；`surface` 实心 + 右侧 1px `border` |
| 主区 | `bg`，宽屏页面内容限宽 760（`settings_view`） |

侧栏自上而下固定为：**品牌行（标识 20 + 名称 w700 + 右端收起开关 24）→ 搜索 32 → 我的一天 / 通知 / 看板回收站（34）→ 分隔线 → 看板分区标题（micro 大写 + 计数 + 刷新/新建）→ 看板行 34 → 底部账号 + 设置（同一行）**。

侧栏收起是**同一个开关**：展开时在品牌行右端、收起后在图标条顶部，都是 24×24、`Icons.first_page` / `Icons.last_page`（竖条 + 箭头，方向表示收/展），tooltip 跟着变。**不要**把开关塞进搜索行——搜索框要保持满宽，开关也不该跟搜索抢注意力。

## 1.7 列表页骨架（宽屏也不例外）

所有列表型页面（我的一天 / 通知 / 看板回收站 / 账号 / 通知设置）用同一套骨架，不许各页自己发明：

```
DeckPageWidth(maxWidth: 760)   ← 只夹宽度、居中，不碰高度
├── 页头：Padding(DeckSpace.sectionHeader) { 图标 16 + 标题 15/w700 + Spacer + 操作 }
├── Divider(1, border)          ← 这一条保持整窗宽，像工具栏的收边
└── 列表：ListView(padding: DeckSpace.listPage)
```

- **限宽 760**：桌面上窗口经常 1400+，列表行拉满整窗时眼睛要从左边扫到最右边才找到尾部日期，等于没设计。超出的宽度变成左右留白，行本身不超过 760。
- 限宽用 `DeckPageWidth`（按父级约束算），**不要**自己拿 `MediaQuery.sizeOf().width` 推内边距——那是整窗宽度、含侧栏，算出来的居中会整体偏右。
- 手机上可用宽度本来就小于 760，`DeckPageWidth` 原样返回，页面看上去就是「单层 16 内边距」的老样子。
- **760 是默认值，不是硬规定**：设置 → 外观 → 内容宽度 可以在「定宽 / 全宽」之间选，`DeckPageWidth` 直接读这个偏好（`DeckContentWidth.full` = 不夹宽度）。列表页不要再自己判断设置项，也不要把 760 抄成本地常量。
- 设置页也**跟随这个偏好**：定宽时居中 760，全宽时拉满——和列表页同一口径，不要在设置页里另写一个宽度。

## 1.9 设置页结构

设置页是「分组卡片 + 行」，不是「一个设置项一节」。规则：

| 位置 | 规矩 |
| --- | --- |
| 页头 | `设置` headline w700 + 同一行右侧灰字 `host · 用户名 · vX.Y.Z`，下方一条 hairline；不再单独一段介绍文字 |
| 分组标题 | 组名 `title` 15 w700 + 右侧一句灰字说明（`DeckGroup.hint`），组间上间距 20 |
| 分组容器 | `surface` 底、1px `border` 描边、圆角 10、`Clip.antiAlias`；组内行与行之间一条 1px 半透明 hairline |
| 行 | 高 48（有第二行小字时自动变高），左图标 16 `sub` 色，标题 `label` 13 w500，小字 `caption` 11.5 `faint`，右侧摘要 `caption` `faint`，箭头 16 |
| 两三个选项 | 行内小分段 `_MiniSeg`（高 20，选中项 `surface` 底 + w600），不要铺一整条分段控件 |
| 四五个选项 | 行尾「当前值 + 箭头」，点开下拉（`_PickRow`），选中项前面打勾 |
| 开关 | 行尾 `Switch.adaptive`，行本身不点 |
| 颜色类 | 行尾一排 14px 圆点，选中的套 1.5px `text` 描边 |
| 关于 | 两组：「关于」= 许可协议（chevron）/ 第三方组件（右侧「N 个组件」+ chevron），组名右侧挂 `appName vX.Y.Z`；「更新」= `UpdateSection` |
| 文字大小 | 选项按平台给：移动端（Android/iOS 有系统字号）含「跟随系统」，桌面端只有 小/标准/大/特大——macOS/Windows/Linux 不提供系统字号，Flutter 桌面端 `textScaler` 恒为 1，摆一个选了没反应的选项更糟。存量配置是 `system` 的，桌面端按「标准」显示 |
| 二级页 | 桌面端不 push 整页（会把侧栏顶掉），而是换 `PanelView`（`licenses` / `thirdParty`）让右栏换内容；页头按 1.95 的 `DeckPaneHeader`，返回回设置。窄屏仍 push 整页 |

古代写法（组名 → 两行说明 → 整条分段控件）一屏只放得下三组，扫读时每行都在解释自己，
所以改成上面这样：说明只出现在分组标题右边，行里只留「是什么 → 当前值」。

## 1.99 弹窗还是跳页

界面里出现「这块内容是弹出来，还是换一页」的分歧时，先看两件事：**它会不会改变用户当前的位置**，**内容量是否超过一屏**。

| 判据 | 弹窗 | 跳页 / 右栏面板 |
| --- | --- | --- |
| 操作深度 | 看一眼、改一项开关、填 1–3 个字段；关掉就回到原处 | 还要再往下钻一层，有返回栈，需要和侧栏并行浏览 |
| 内容量 | 宽 ≤ 480、高 ≤ 560（约窗口 70%）、最多 3 组元素、**不需要滚动** | 长列表、长文档、分页、筛选、搜索、横向分栏，必须滚动才看得完 |

三条硬规则：

- **确认型（删除、放弃改动、退出登录）一律弹窗**，不管字数多少。它要打断手头动作，拿整页去承载一句询问是浪费导航。
- 从设置里点进去的「看类」内容（许可协议全文、第三方组件 18 条）走跳页 / 右栏面板，因为内容必然超过一屏；「做一件事」的（添加账号、赞赏）走弹窗。
- 同一功能在手机和桌面不必同形：屏幕窄，弹窗会盖掉大半屏，所以手机保持整页（赞赏＝手机整页 / 桌面弹窗）。

自查现有页面：添加账号 → 弹窗；许可协议 / 第三方组件 → 面板；设置页 → 跳页；卡片详情（4 个标签）→ 跳页；赞赏 → 弹窗。

弹窗本身只允许一种外壳：`DeckDialog`（设计稿 11 帧）。**禁止再写 `AlertDialog` 或自绘 `Dialog`**，也不要每次挑不同的宽度和按钮位置。

## 1.991 弹窗规范（`DeckDialog`）

结构自上而下四段，缺哪段就整段省掉：

| 段 | 内容 | 规格 |
| --- | --- | --- |
| 头部 | 可选 26 圆角图标（危险操作红底）+ 标题 + 一行说明 | 标题 13/600 `text`，说明 11 `faint`；右侧统一关闭 ×；头部下一条 hairline（`border`） |
| 内容 | 表单 / 列表 / 预览 / 纯文字 | 内边距 14/16；纯确认弹窗整段省略；列表型传 `flushContent` 让行自己带内边距 |
| 底栏 | 左侧一句灰色注解 + 右侧按钮 | 注解 11 `faint`（「不可撤销」「点一行即生效」）；按钮只用 `DeckButton(dense: true)`：**取消 ghost 在左、主动作 primary 在右、危险动作用 `DeckButtonKind.danger` 红实心** |
| 外框 | — | 圆角 10、`surfaceHi` 底、1px `border`、`DeckShadow.floating`、遮罩 `black 42%` |

宽度只有三档（`DeckDialogWidth`），不要再自己挑数字：

- `sm` 380：确认、危险确认、单行输入、来源选择；
- `md` 460：单选/多选列表、表单、成员与文件选择器、赞赏；
- `lg` 720：内容型——附件预览、卡片详情、搜索、同步冲突。

窄屏一律取「屏宽 − 48」，下限 280。内容最高占屏 82%（`maxHeightFactor` 可调），超了内容自己滚，绝不把按钮行挤出屏幕。

调用入口固定三个：

- `showDeckDialog<T>(context: …, builder: …)`：所有弹窗的 `showDialog` 入口（统一遮罩、可点遮罩关闭）；
- `confirm(context, title:, detail:, danger:)`：二次确认；
- `promptText(context, title:, hint:)` / `showDeckChoice(context, values:, labelOf:)`：单行输入 / 单选列表。

行内选项统一用 `DeckDialogOption`（行高 ≥ 40、14 的圈/方勾、可挂第二行小字 + 右侧说明）。只有「内部自带页头和页签」的复杂弹窗（目前只有卡片详情）用 `DeckDialogShell` 只借外壳，其余一律 `DeckDialog`。

手机端的底部面板（附件来源选择）不属于弹窗体系，仍用 `showModalBottomSheet`，但行复用 `DeckDialogOption`，视觉和桌面弹窗一致。

## 1.985 新建看板（弹窗）

侧栏看板区右上角「+」打开 `showNewBoardDialog`（`DeckDialog`，460 宽），不再就地长出一个输入框：

| 区块 | 内容 |
| --- | --- |
| 头部 | `add` 图标 + 标题「新建看板」+ 说明「名称、颜色、到期提醒一次设好；建好直接打开，之后还能在看板设置里改」 |
| 名称 | `DeckField`（autofocus，回车即创建）+ 灰字「必填 · 最多 100 字」 |
| 颜色 | 8 色圆点（同一份 `deckBoardColors`），选中描边 + 勾 |
| 到期提醒 | 三档分段（关闭 / 仅指派给我的 / 提醒全部），默认「仅指派给我的」，配一句「跟随「我的 → 通知」总开关」 |
| 同步到系统日历 | 开关行（默认关），右侧灰字说明 |
| 底栏 | 左注「创建后直接进入这块看板」，右「取消（ghost）+ 创建（primary，名称为空时禁用）」 |

- 创建分两步：`POST /boards` 只收 `title` + `color`；`notify-due` 与 `calendar` 是板级 config，建完拿到 id 再补写。补写失败只报错不回滚（看板已经建好）。
- 成功后关弹窗、选中新看板、右侧即切到看板视图。

## 1.98 赞赏（请我喝咖啡）

入口在设置 → 关于组最后一行（`Icons.coffee_outlined`，hint「赞赏支持」）。桌面端按 1.99 的规则出弹窗 `showDonateDialog`（`lib/src/ui/features/account/donate_dialog.dart`），手机端仍是「我的 → 请我喝咖啡」整页。两侧共用同一张卡片 `DonateCard`（`lib/src/ui/features/account/donate_card.dart`），不再各写一份。

| 元素 | 规格 |
| --- | --- |
| 弹窗 | `DeckSurface` 宽 420、`DeckRadius.lg`、内边距 `DeckSpace.xxl`，阴影 `tileShadow` 28/12；不另加弹窗标题（卡片里那句就是标题） |
| 卡片外框 | 弹窗里 `DonateCard(bare: true)`，只画内容，避免大小两层描边；手机整页用默认值自带外框 |
| 头部 | 图标 22 accent → 标题 `DeckType.title` w700 → 说明 `DeckType.caption` sub |
| 二维码块 | 白底容器（`ClipRRect` + `DeckRadius.md`）内边距 8，图 260×260 |
| 按钮 | `PrimaryButton` dense，**固定宽 264 与二维码块对齐**，不要让它缩成小胶囊浮在卡片中间 |
| 脚注 | `DeckType.micro` faint：赞赏纯自愿、不解锁任何功能 |

规则：
- 二维码图走 `assets/branding/donate.png`，白底容器是硬需求（深色主题下也必须是白底，否则扫不出来）。
- 「保存收款码」两端都留，都走 `FilePicker.platform.saveFile`（手机上是系统另存为，桌面上是原生保存面板）；不要改成写应用私有目录，安卓上用户翻不到。
- 赞赏不再有 `PanelView` 面板，侧栏齿轮不会因为它点亮；`PanelView` 只剩看板 / 我的一天 / 通知 / 回收站 / 设置 / 许可协议 / 第三方组件。

## 1.97 登录表单与「添加账号」

登录这件事只有一个组件：`LoginPanel`（`lib/src/ui/features/account/login_panel.dart`）。它只管表单本身——地址输入 → 「在浏览器中登录」（等待授权时换成进度卡片）→ 出错提示 → 「已有应用密码？手动填写」兜底，外壳（页面 / 弹窗 / 列表内展开）由调用方决定。

| 调用方 | 外壳 | 参数 |
| --- | --- | --- |
| `LoginView` | 首次启动整页：品牌 logo + Deck Desktop + 欢迎语，居中一列 360 | `dense: false`（多一行「浏览器会打开授权页」的说明，间距松一档） |
| `add_account_dialog.dart` | 桌面端弹窗：宽 380 卡片、标题 `title` 15 w700 + 一行 `caption` faint 说明 + 底部右对齐「取消」 | `dense: true` |
| `MeAccountsPage`（窄屏「我的 → 账号」） | 账号列表底下展开这一段，左对齐「取消」 | `dense: true` |

规则：
- 三处的字段、按钮、错误样式、手动兜底完全由 `LoginPanel` 决定，调用方不要再各写一份（以前设置页那份 `AddAccountBlock` 和登录页那套就是两份，文案和间距都对不上）。
- 侧栏账号菜单的「添加账号…」：宽屏弹这个弹窗（不切页），窄屏仍是「我的 → 账号」页并展开表单。

## 1.94 通知中心（列表 + 询问式动作）

- 一条通知 = 卡片：左侧来源图标 → 标题（服务端渲染的一句话，未读 600 字重） → 可选补充说明 → meta 行（来源标签 · 相对时间 · 可跳转时右端一个箭头）。
- **来源**不止服务端通知：到期提醒、未读评论也并进同一个收件箱，靠图标和 meta 行里的来源标签（到期 / 评论 / deck / calendar）区分；角标只算一个数。
- **询问式动作**（Nextcloud `actions`：接受 / 拒绝 …）画在卡片底部通栏，上方一条 hairline，与正文一起缩进：
  - `primary` → `DeckButton(primary, dense)`；`DELETE` → `DeckButton(secondary, tint: danger)`；其余 → `ghost`。
  - 点击后整条进入 busy（按钮转圈 + 行尾「处理中…」，其它动作禁用）。
  - 成功即标记「已处理」，**条目留在列表里**（服务端本来就会撤掉通知，本地这份是「我批过什么」的记录）：动作行换成灰字 `已处理 · 3 分钟前`，按钮不再出现，也不可能被重复点。
  - 浏览器型动作同样先标记已处理再开窗口，避免重复点击重复开窗。
  - 失败用 SnackBar 报错并复原，条目保留、按钮仍可点。
  - 需要浏览器或带参数的动作一律交给系统浏览器，不在应用内猜请求体。
- 列表首位放一行页面级摘要「有 N 条在等你处理」：只统计**有动作且尚未处理**的条目（已读但没点过动作照样算待办，点过动作的不再算）。
- **删除**：桌面**不做滑动删除**——行尾 hover 显示垃圾桶图标，右键菜单「删除通知」；只有触屏（窄屏 / 手机）才保留左滑删除。两处都走同一个 `_dismiss`（本地先删 + 尽力删服务端）。

## 1.93 系统日历同步（双向）

一次同步 = 先写（Deck → 日历）再读回（日历 → Deck），两边各记一份「上次同步的样子」当基线：

| 谁改了 | 结果 |
| --- | --- |
| Deck 改到期日 / 标题 / 标记完成 / 删除卡片 | 改或删掉那条日程（完成、清空到期日都删日程） |
| 日历里把日程拖到别的日子 | 写回卡片到期日（PUT 一次，走离线队列） |
| 日历里删掉日程，且 Deck 侧自上次同步后没动过 | 清空卡片到期日 |
| 日历里删掉日程，但 Deck 侧刚改过 | 重建日程，不吞 Deck 的改动 |
| 两边都改 | 谁后改谁生效：日程 `lastModified` 与卡片 `lastModified` 比，输的一侧被覆盖 |

规则：
- 一对一绑定：一张卡最多一条日程，`cardId → {eventId, dueMs, title, cardModified, eventModifiedMs}` 存在 meta 键 `calendar_events`。
- 写完后立刻把 `eventModifiedMs` 刷成写入时刻，读回时早于基线 +1.5 秒的变化不算外部改动，避免自己写的被当成用户改的。
- 读回失败（没权限 / 通道异常）整轮跳过对账，**不能**把「读不到」当「日程被删光」。
- 卡片不在本地缓存里（看板还没拉下来）时跳过，不断绑定，免得重写时多出一条重复日程。
- 触发时机：启动一次、切回前台一次（60 秒内不重复）、卡片保存后、设置页「立即同步」。
- 关掉开关只停同步，不删已经写进去的日程。
- 设置页「日历」组的行顺序：`同步到系统日历` 开关 → `写入哪个日历`（开启后） → `立即同步`（开启后）。

## 1.915 性能计时（`Perf`）

启动、切页、拉数据到底花了多久，不靠猜也不靠 `--profile` 才看得到：每一条都写进
本地日志（模块 `perf`），出问题让用户导出日志就能读时序。

| 规则 | 说明 |
| --- | --- |
| 开关 | **只在非 release 构建里打开**（`Perf.enabled = !kReleaseMode`）。production 包不建 Stopwatch、不挂帧回调、不写 `perf` 日志 |
| 形态 | 一行一条：`名字 123ms（启动 456ms） · 关键数量`；搜索模块 `perf` 即可按时间顺序读成一条链路 |
| 分段 | `Perf.span('boot.kernel')…end(note:)`；中途慢在哪一段用 `lap()`。`Perf.mark()` 只记时间点 |
| 启动链路 | `boot.binding → boot.locale → boot.kernel → boot.container → boot.window → boot.settings → boot.runApp → boot.first-frame`，每段都要有名字，新的启动步骤也要接一段。`boot.log-attach` 在**后台**发出去（`_attachLogs()`，不 await），所以它在汇总里可能比 `first-frame` 还晚回来 |
| 首帧后 | `late.tray / late.log-align / late.sync.flush / late.notify.restart / late.update.check / late.calendar.pull` 各自计时，用来验证「延后初始化」没有反过来把别的事拖慢 |
| 页面渲染 | 页面外面套 `PerfPage(name:)`：记「挂载 → 首次上屏 → 第 2 帧」，常挂页面（窄屏 IndexedStack）再记「切到前台帧」 |
| 数据就绪 | 数据到位处用 `PerfDataReady(name:, id:, detail:)`：同一份数据只记一次，`detail` 写「几列 / 几卡」 |
| 用户感知 | `Listener.onPointerDown → Perf.noteInput()`，`panelView` 变化 → `Perf.markNav()`；页面日志尾部自动带「点击后 Xms」 |
| 前 5 帧 | 逐帧各写一条：`frame#1 build 45ms · raster 18ms · 距上一帧 Xms`。首帧慢到底是 build 慢、raster 慢，还是两帧之间空了一大段（等平台线程 / 等资源），只有逐帧看才知道 |
| 首建 | `Perf.spanOnce('frame.app' / 'frame.shell')`：只记第一次 build，后续重建不计，避免噪音 |
| 窗口 | `win.loadBounds / win.props / win.show` 三段：窗口属性走在 runApp 之前，是「窗口多久能看见」的直接成本 |
| 口径 | **判断启动快慢只认 profile / release 数字**；debug 是 JIT，`frame.app` 这类纯 Dart 构建会被放大两三个数量级（实测 122ms vs 1ms），只能同模式横比，不能拿来下结论 |
| 帧抖动 | `PerfFrames` 每秒汇总一次，只在出现 > 32ms 的帧时写一行：`build 最大 … / raster 最大 …`（build 慢查重建，raster 慢查阴影/模糊/大图） |
| 对比 | 启动完成 5 秒后写一行 `boot 汇总`：各段耗时 + `late` 最慢项。对比两个版本只看这一行 |
| 缓冲 | 日志 attach 之前的刻度先进内存（连同**打点时刻**），`Perf.flushBuffer()` 补写，别让启动前几步丢在日志外 |
| 顺序 | `Perf.write` 只有在「缓冲已空且日志已绑目录」时才直写；其它情况一律进缓冲。绑目录与补写之间还有几毫秒，那几毫秒里直写会插到更早的刻度前面去 |
| 不挡启动 | 日志目录（`getApplicationSupportDirectory` + 建目录）是**平台通道往返**：实测首次 ~190ms、第二次 ~18ms，贵的不是磁盘而是启动期平台线程在忙。这类「用户看不见、只影响事后排查」的准备一律发出去不等，未绑目录期间的日志由 `DeckLog` 收在内存（上限 300 行）等绑定后补写 |

## 1.92 本地日志

出问题要能把现场拿回来，但不能拿用户的密码。

| 元素 | 规则 |
| --- | --- |
| 存储 | `应用支持目录/logs/deck-YYYY-MM-DD.log`，一天一个文件，纯文本一行一条：`时间 · 级别 · 模块 · 消息` |
| 脱敏 | 落盘前统一过 `redact`：`Basic/Bearer` 凭据、`password/token/secret/apikey` 类键值、URL 里的 `user:pass@` 全部打码；`http` 模块只记 `METHOD path → 状态码 耗时`，不记 header / body / query |
| 写入 | 内存缓冲，**攒够 40 条 / 8KB、或距首条 800ms** 任一先到就一次性 append（`flush`）；写失败把这一批塞回队头下次再试，不逐条重试，不影响业务。关掉开关立刻停写并丢掉未落盘的一批，已有文件保留 |
| 强制刷 | 进程要没了必须调 `flushNow()`：桌面退出走 `ShellController.quit()`，移动/切后台走 `AppLifecycleListener(onHide/onPause/onDetach)`，导出前先刷——否则最后那几十条（往往正是出事前的那几条）会跟进程一起没 |
| 自剪 | 落盘后按「保留跨度」删过期天文件，再按「存储上限」从最旧的删，**至少留一份**；但**跨天才必裁，平时 5 分钟内最多裁一次**（裁剪要遍历目录 + `stat` 每个文件，跟着 800ms 节奏跑纯属浪费） |
| 埋点 | `app`（启动现场、崩溃）、`http`（拦截器）、`sync`（离线队列重放结果）、`calendar`（对账结果与读失败）、`notify`（到期提醒排期、服务器通知下发） |

设置页「日志」组（`LogSettingsGroup`），5 行按顺序：

| 行 | 交互 |
| --- | --- |
| `记录日志` | 开关 |
| `保留时间` | 右侧「7 天 + 箭头」，点开单选弹窗 1 / 3 / 7 / 30 天 |
| `存储上限` | 右侧「10 MB + 箭头」，点开单选弹窗 2 / 10 / 50 MB |
| `查看日志` | 右侧「128 条 · 1.2 MB + 箭头」→ 桌面换右栏 `PanelView.logs`，窄屏 push 整页 |
| `清理日志` | 行内 `DeckLinkButton(danger)`「清理」，二次确认后清空 |

日志查看器（`LogsPage`，二级面板）：
- 页头 `DeckPaneHeader`：标题 `日志` + 同行灰字「保留 7 天 · 128 条」，右侧 刷新 / 导出 / 清空（danger 色）。
- 工具行：`DeckSegmented`（全部 / 警告 / 错误）+ 搜索框 + `跟随最新 / 暂停`。
- 列表：等宽小字 `HH:mm:ss.SSS · LEVEL · 模块 · 消息`，ERROR 红、WARN 橙、INFO 蓝；分页读旧（首屏 200 条，滚到底「加载更早的日志」）。
- 性能口径（别改回去）：
  - 读：从文件末尾**按 128KB 块倒着读**，攒够这一页就停，不整份 `readAsLines` 再倒着筛。
  - 条数统计：按文件缓存「字节数 / 换行数 / 修改时间」，追加后只数新增那段；每次刷新不再把整份日志解一遍。
  - 「跟随最新」每 3 秒先比一次目录指纹（文件 + 大小 + mtime），没变就整段跳过，不重读、不 `setState`。
  - 选中：整份列表外层一个 `SelectionArea`，行内只用 `Text`；不要退回「每行一个 `SelectableText`」。
- 底部一行：`保留 7 天 · 上限 10 MB · 当前 128 条 / 1.2 MB`。
- 导出写成 `应用支持目录/logs-export/deck-log-<时间戳>.log` 并把路径复制到剪贴板——**不写进会被裁剪的 `logs/`**。

## 1.91 应用内浮层通知

- 系统通知之外，应用自己再浮一张：右上角一叠，露 3 张，每张 6 秒自动消失，可手动关；再多就折成一条「还有 N 条通知」。
- 宽度：桌面 340，窄屏 `屏宽 - 24`；用 `DeckSurface` + 比普通面板重一档的阴影（临时层，不该看着像页面里的卡片）。
- 内容：`notifications_active` 图标 → 标题（最多两行）→ 正文 → 关闭 X。
- 点击：带卡片的目标 → 回看板并打开那张卡；到期汇总 → 跳「我的一天」；更新提示 → 换右栏到设置页。
- 发现新版本也走这条通道（不再只藏在设置页）：标题「有新版本 x.y.z」+ 一句「点开去设置里下载并重启」，同一个版本只提示一次（`update.notified.version`）。换包要退出应用，所以浮层只做提示，真正的下载入口仍是设置页「更新」分组。
- 到期汇总按天去重，0 张不提示。
- 不做四档通知开关：保留原有的「到期提醒 / 服务器通知」两个开关，浮层只是系统通知的补充通道。
- 队列留 12 条（`InAppNoticeCenter.maxKept`），更旧的挤掉；点折叠条展开成完整面板（标题「通知」+ 收起 + 关闭，列表最高 `屏高 × 0.62`，能滚）。
- 展开期间 `hold` 住自动消失，收起后重新计时——不然用户还没看完就散了。面板里关掉最后一条、或点「关闭」清空，面板自己收起。

## 1.905 提示（提示 ≠ 通知）

应用里「临时反馈」只有两条通道，别处不许各自弹：

| 通道 | 管什么 | 长什么样 | 代码 |
| --- | --- | --- | --- |
| **提示** | 一次操作的结果：已保存、已复制、已恢复、请求失败 | 窗口**顶部正中**一条，一条顶一条，成功/中性 2.6s、失败 4.2s 自动收，点一下提前收 | `context.toast / toastSuccess / toastError`（`ui/util/feedback.dart`）→ `FeedbackCenter`（`state/feedback_center.dart`）→ `AppToastHost`（`ui/features/feedback/app_toast_host.dart`） |
| **通知** | 跟操作无关、值得看一眼的事：到期汇总、新版本、被指派 | 右上角一叠、向上摞、超出折叠（见 1.91） | `InAppNoticeCenter` + `InAppToastHost` |

规则：
- 底部不再有 `SnackBar`：它会压住新加的卡片、跟底部同步条/报警条抢位置。全应用 18 处 `ScaffoldMessenger.showSnackBar` 已收口到 `context.toast*`。
- 提示一次只挂一条：连着两次保存成功，排队看一条过时的「已保存」没有意义，新的直接顶掉旧的。
- 失败要给 `detail`（原因/路径），成功不要啰嗦；文案仍在 i18n 里。
- `AppToastHost` 挂在 `app_shell` 的 `Stack` 里、通知之下：没有提示时 `IgnorePointer` 完全不参与命中测试。

## 1.96 页头体系（右侧内容区）

右侧每一页的页头只有两个组件，按「页面层级」选，不按页面内容选：

| 组件 | 用在哪 | 规格 |
| --- | --- | --- |
| `DeckPageHeader` | 一级页：看板、我的一天、通知、看板回收站 | 高 `DeckSize.boardHeader` 56、**不铺底色**（跟页面同底）、`leading` 放 10 的看板色点或 16 的 accent 图标 → 标题 `title` 15 w700 → 第二行 `micro` 10 faint 说明 → 右侧整组动作（间距 6，图标按钮 28）→ 底边 `DeckHairline(color: border)` |
| `DeckPaneHeader` | 文档 / 二级页：设置、许可协议、第三方组件、单包条文 | 标题 `headline` 20 w700 → 同行右侧 `caption` 11.5 faint 说明 → 可选返回箭头 → 底边同一条 `border` 线；不设固定高度，由页面 `padding` 决定（列表页 16、文档页 `DeckSpace.page`） |

规则：
- 同一层级必须只有一个页头实现。以前四页各写一套（13/15 两种字号、看板那套还铺了一层 `surface` 底），切页时页头会跳。
- 页头横向内边距跟着各自内容走：看板内容 26 → 头 26/18；列表页内容 16 → 头 16/16；都在 `DeckPageWidth` 里，所以「定宽」模式下标题和列表左边缘对齐。
- 页头的底边比行间分割线实一档：用 `DeckPalette.border`（`DeckHairline(color:)`），行内才用 `divider`。
- 页头动作只收 `IconBtn`（16 图标 + 5 内边距 = 26 热区，和 `.iconbtn` 28 框对得上）。`TitleBarAction` 是窄屏 `MobileTitleBar` 的件，内部写死 24，塞进桌面页头会让同一操作（比如各页的刷新）比别的页面大一圈——同一个操作在两种页头里各用对应组件，别混用。

## 1.95 二级面板（许可协议 / 第三方组件）

桌面端从设置点进「许可协议」「第三方组件」，以及第三方组件列表里点某个包：

| 元素 | 规格 |
| --- | --- |
| 容器 | 侧栏不动，只换右栏；内容 `DeckSpace.page` 内边距 + `DeckPageWidth` 限宽（跟随「内容宽度」设置） |
| 页头 | `DeckPaneHeader`：返回箭头 24 → 标题 `headline` 20 w700 → 同行右侧灰字说明 `caption` faint → 下方 hairline；右侧可挂一个 15 的图标按钮（如「打开仓库」） |
| 层级 | 第三方组件：列表 → 单包条文，都在同一个右栏里换内容，返回一级一级退 |
| 入口态 | 进这两个面板时侧栏齿轮保持点亮（它们挂在设置下面） |
| 窄屏 | 不用这套：`MeView` 里直接 push 整页，页头是 `MobileTitleBar` |

## 1.85 看板页（列视图）

设计稿 01/02 帧的口径，数值都在令牌里：

| 元素 | 规格 |
| --- | --- |
| 看板头部 | 高 `DeckSize.boardHeader` 56，左右 26/18；左起色点 10 → 看板名 `title` 15 w700 → 规模 `micro` 10 faint；右起 视图分段 → 竖线 → 筛选 → 同步 → 竖线 → ⋯ |
| 列轨道 | 内边距 26 / 18 / 26，列间 14；列宽 `DeckSize.boardColumn` 278（手机按屏宽算） |
| 列容器 | 内边距 8，圆角 10；底 `DeckPalette.column`、描边 `columnLine`：暗色是 +2% 白的膜，浅色是 −4% 黑的浅槽（页面 `#F6F6F8` → 列槽略深 → 纯白卡片三层）。浅色最初照设计稿不画底，结果列和页面同色分不出边界，已改 |
| 列头 | 上 2 / 下 4；列名 `body` 12.5 w600，张数 `micro` 10 + `DeckPalette.pill` 胶囊，右侧 ⋯；筛选中张数变「命中（accent）/ 总数」、胶囊换 accent 淡底 |
| 卡片 | surface + `border` + 圆角 8 + `DeckPalette.tileShadow`；标题 `label` 13、行高 1.35；内边距 10/8/4/8，卡间距 8 |
| 卡片底栏 | **一行**：标签色条（14×4）→ 到期/完成 chip（10 号 w600，padding 2/6）→ 评论/附件计数 → 负责人头像 20 贴右 |
| 添加卡片 | `DeckDashedBox` 32 高虚线框，`+` + 文案左对齐、faint |
| 列头色点 | **不画**：Deck 的列没有颜色字段，按位置编颜色会被读成状态色 |

## 1.8 看板筛选

筛选不是「查询器」，是**临时收窄视野**。四条硬规则：

| 位置 | 形态 | 规则 |
| --- | --- | --- |
| 头部 | 漏斗 + 「筛选」，与视图切换同一组 | 生效时 accent 底 + 条件数徽标；手机只留图标 |
| 面板 | 锚在按钮下方的 332 宽面板 | 标签 / 到期 / 指派给 / 其他四组，**勾选即生效**，没有「应用」按钮 |
| 条件条 | 头部下方 36 高，每个条件一个可 × 的胶囊 | 没有筛选时整条不渲染，不白占高度；右侧是「显示 N / 总数 张」 |
| 列头 | 筛选中变「命中 / 总数」，命中数用 accent | 无命中的列不装空，写「筛选中已隐藏这一列的卡片」 |

- 语义：**同组内「或」，跨组「且」**。勾两个标签 = 任一命中（符合直觉）；到期是单选（逾期 / 本周内同时选会互相吞掉），含「无到期」用来捞漏排期的卡。
- 筛选条件**不落盘、不按看板记住**：切走再回来就清空。记住会让用户下次打开看板以为卡片丢了。
- 筛选同时作用于列视图、到期视图、时间线——三处卡片集合必须一致。

## 2. 文字层级

| 用途 | 令牌 | 取样式 |
| --- | --- | --- |
| 页标题（设置页、引导页） | `headline` 20 w700 | `DeckText.headline()` |
| 分区标题 / 页内主标题 | `title` 15 w700 | `DeckText.title()` |
| 列表主标题、卡片标题 | `label` 13 w500–w600 | `DeckText.label(weight: …)` |
| 正文、说明段落 | `body` 12.5 | `DeckText.body()` |
| 辅助信息、行内右侧摘要 | `caption` 11.5 | `DeckText.caption()` |
| 计数、徽标、脚注、行内元信息 | `micro` 10 | `DeckText.micro()` |

- 颜色配比固定：主标题 `text`，说明 `sub`，弱化/元信息 `faint`。不要给 `faint` 文字再加透明度。
- 卡片标题用 `label`，不要用 `body` 再配 w500——同类信息在不同页面必须同字号。

## 3. 页面骨架与间距

| 位置 | 值 |
| --- | --- |
| 桌面页面外边距 | `DeckSpace.page`（左右 36、上下 26） |
| 移动端列表页左右边距 | 16（`DeckSpace.xxl`） |
| 移动端列表页上下边距 | 上 10–12、下 16 |
| 分区之间 | 12（`DeckSpace.xl`） |
| 分区标题距内容 | 6（`DeckSpace.sm`） |
| 同一分区内相邻行 | 4（`DeckSpace.xs`） |
| 卡片内边距 | `DeckSpace.card`，需要紧凑时 `12/10/10/10` |

宽屏页面顶部统一：一行图标 + 页标题（`DeckText.title`）+ 弹性区 + 右侧主操作 `IconBtn`，下面一条 `Divider(height: 1)`。移动端用 `MobileTitleBar`，不要在页面里再画一层标题。

## 4. 组件优先

| 需要什么 | 用哪个 |
| --- | --- |
| 卡片/面板/设置项容器 | `DeckSurface`（`radius` 默认 8，`highlight` 表示当前项） |
| 常规列表行 | `DeckListTile` |
| 设置页分组 | `DeckGroup`（组名 + 一句灰字说明 + 一张卡片，组内行间一条 hairline） |
| 设置页行 | `DeckRow`（图标 → 标题(+可选一行小字) → 右侧摘要 → 可选箭头；整行可点） |
| 输入框 | `DeckField` |
| 长文本 / Markdown 字段 | `MarkdownEditor`（工具条 + 写/预览两态，存原样 Markdown，见 4.2） |
| 按钮 | `DeckButton`（`primary` / `secondary` / `ghost` / `danger` 四种，两档高度，见 4.1） |
| 行内文字操作 | `DeckLinkButton`（「清空」「重试」「展开」「加载更多」这类链接式动作，见 4.1） |
| 文本标签/计数 | `DeckTag` |
| 分隔线 | `DeckHairline`（横/竖/缩进；线宽 `DeckStroke.hairline`，颜色 `DeckPalette.divider`）、分区间距用 `DeckDivider` |
| 切换卡（分段） | `DeckSegmented<T>`（`DeckSegSize.mini/compact/regular` × `DeckSegTone.raised/accent` × `fill`） |
| 图标按钮 | `IconBtn` |
| 到期 / 已完成标记 | `DueChip` / `DoneChip` |
| 标签色点 | `LabelDots` |
| 空态 | `EmptyHint` |
| 错误条 | `ErrorBanner` |

视图里**不再手写** `BoxDecoration(color: surface, border: …, borderRadius: …)`、`InputDecoration(…)`、裸 `ElevatedButton`。找不到合适组件时先补组件，再写页面。

## 4.1 按钮体系

只有两个组件、两档高度、四种语气。**所有可点按钮都从这里出**，页面里不允许再出现裸 `FilledButton` / `OutlinedButton` / `TextButton`，也不允许在按钮外面套 `SizedBox(width:/height:)` 或塞 `padding`。

| 组件 | 档位 | 高度 | 水平内距 | 字号 | 用在哪 |
| --- | --- | --- | --- | --- | --- |
| `DeckButton` | 默认 | `DeckSize.button` = 38 | 16（ghost 10） | `DeckType.label` 13 / w600 | 表单提交、弹窗底部、空态主行动、卡片底部 |
| `DeckButton` | `dense` | `DeckSize.buttonDense` = 32（与 `listRow` 齐平） | 12（ghost 8） | 12（caption+0.5） | 行内、工具栏、列表项右侧 |
| `DeckLinkButton` | 默认 | `DeckSize.link` = 30 | 0（靠间距排） | `DeckType.body` 12.5 | 行尾链接式操作：选择 / 清空 / 标记完成 / 取消 |
| `DeckLinkButton` | `dense` | `DeckSize.linkDense` = 26 | 0 | 11.5 | 更紧的行尾：加载更多、重试、展开 |

四种语气：`primary` 实底 accent（一个区域只留一个）、`secondary` 浅底+描边（并列的次要动作）、`ghost` 纯文字+accent（弱化但仍算按钮）、`danger` 实底 danger（删除/清空这类不可逆）。

约定：

- 高度和内距由组件定，**使用处禁止写死** `width` / `height` / `padding`。要撑满父宽用 `expand: true`（表单主按钮、弹窗主按钮），不要写 `SizedBox(width: 264)`。
- 文字行高钉 1.15，禁用态走 `surfaceHi` 底 + `faint` 字，不要自己配灰色。
- hover / 按下有叠层反馈（实心白色 10%/18%，浅底 accent 8%/14%），鼠标指针是手型；桌面端 `tapTargetSize.shrinkWrap`，触屏 `padded`。
- `dense` 只用于行内与工具栏；**卡片底部、弹窗底部、表单提交、空态主行动一律默认档**。
- 同一屏里的同类动作必须同一档位。典型反例：「我的一天 / 通知 / 回收站」页头的刷新按钮，宽屏走 `IconBtn`、窄屏走 `TitleBarAction`，不能一个 28 一个 24。
- 例外只有一种：整块区域本身就是可点形状（如看板末尾「＋ 添加卡片」占满一列的虚线槽位），它属于区域占位而不是按钮，可以自绘，但字号/颜色仍取令牌。


## 4.2 Markdown 编辑器（`MarkdownEditor`）

卡片描述这类字段存的就是 **Markdown 原文**（Deck 服务端、网页端都是这个口径），所以客户端不做富文本模型，只做「给文本加标记」的辅助工具条 + 只读预览。

- 组件：`lib/src/ui/widgets/markdown_editor.dart`，只吃一个 `TextEditingController`，外壳交给调用方；`initiallyPreviewing` 可让它进来就停在预览态（纯展示场景）。
- 工具条高度 `DeckSize.toolbar`（32），按钮 `DeckSize.toolButton`（26，圆角 6）；分组：B/I/U ｜ H1–H3 ｜ 待办·无序·有序 ｜ 链接，右侧「写/预览」分段开关。
- 宽度 `< compactBreakpoint`（默认 480）时收成「H 下拉 / 列表三合一 / ⋯」，别让窄面板里塞满图标。
- 快捷键：⌘B / ⌘I / ⌘U，⌥⌘1~3 设标题；回车自动续 `- ` / `1. ` / `- [ ] `，空条目回车退出列表。
- 预览用 `flutter_markdown_plus`；两处约定要记住：
  - `<u>…</u>` 是下划线的存法（Markdown 没这语法），组件里自带内联语法 + builder 认它；
  - 渲染前过一遍 `markdownForDisplay()`：把列表项之间的空行去掉，否则「松散列表」里的待办会退化成圆点。
- 摘要类场景用 `markdownToPlain()` 抹掉语法，不要把 `**`、`- [ ]` 直接摆到看板卡片上。

## 5. 列表行（cell）规范

结构固定为：

```
[图标 18] 12 [主标题 label，可折行] 10 [右侧摘要 Expanded flex:2，右对齐] 4 [chevron 18]
```

- **右侧摘要必须贴着右箭头右对齐。** 只写 `textAlign: TextAlign.end` 无效：松约束（`Flexible`）下 Text 的盒子只有文字自身宽度，文字会飘在标题后面。正确写法是撑满槽位再对齐：

  ```dart
  Expanded(
    flex: 2,
    child: Align(
      alignment: Alignment.centerRight,
      child: Text(detail, maxLines: 1, textAlign: TextAlign.end,
          overflow: TextOverflow.ellipsis,
          style: DeckText.caption(color: DeckPalette.faint)),
    ),
  )
  ```

- 右侧摘要单行、超长省略，长度控制在 12 个汉字以内；写不下就把信息挪进下级页面，别指望两行。
- `chevron_right` **只表示进入下一级**；外链用 `open_in_new`；不可点的行不要画箭头。
- 一组 cell 放进同一张圆角卡（`DeckRadius.lg`）里，行与行之间用 `DeckHairline`（1px、`DeckPalette.divider`），不要每行一张独立小卡。
- 每行可点区域高度 ≥ 44；单行行高目标 44–52。
- 主标题不截断：列表里宁可折行也不要 `maxLines: 1 + ellipsis`（行内元信息、右侧摘要除外）。

## 6. 状态与反馈

- 加载：18×18、`strokeWidth: 2` 的环，居中，不遮罩整页。
- 空态：`EmptyHint`，给一句说明 + 一个下一步动作（移动端可省按钮）。
- 错误：`ErrorBanner` 或 `EmptyHint(icon: error_outline)`，必须带「重试/刷新」动作。
- 离线/同步：状态条只读展示，不在页面内做二次提示。
- 按压/悬停：桌面 hover 用 `surfaceHi`，点击反馈走 `DeckDuration.fast`。

## 7. 文案

- 中文优先短词（2–4 字）：通知、同步、外观、语言、反馈与建议、关于。
- 英文 sentence case，不写全大写。
- 说明性短句不加句号；成句说明才加。
- 同一概念跨页面同名：同步 / 到期 / 已完成 / 回收站 / 我的。

## 8. 提交前自查

1. 有没有在视图里写死颜色、字号、圆角、间距？
2. 是不是用了 `DeckSurface` / `DeckListTile` / `DeckSection` 而不是自己拼容器？
3. 列表行有没有落在第 5 节的结构上（图标 → 标题 → 右侧摘要右对齐 → 箭头）？
4. 箭头是不是只用在「进下一级」上？
5. 同一分区内的行距、分组间距是不是 `4` 与 `12`？
6. 空态 / 错误 / 加载三个状态都覆盖了吗？
7. 移动端跑一遍窄宽（360dp）看标题是否折行正常、右侧摘要是否被挤掉。
