# 更新记录

格式按 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号按语义化版本。

## [未发布]

### 改进

- 桌面端切换页面不再重建页面：点过才挂、挂上常驻，切回看板从 76~180ms 降到 4~6ms，
  滚动位置和正在编辑的卡片也不会丢
- 打开看板时并行拉「板信息」和「列与卡片」，并在其中一边没变时直接用本地缓存补齐，
  少一个来回的网络等待
- 卡片摘要按原文缓存，滚动和悬停时不再重复解析 Markdown

## [0.4.15] - 2026-12-26

### 新增

- 安装包按芯片/架构分开下，不再让所有人拉一个全能包：
  - macOS：Apple 芯片 `-macos-arm64.dmg`（约 13 MB）、Intel `-macos-x64.dmg`（约 18 MB），
    原来的通用包（约 27 MB）保留，不确定架构或给旧版本用户升级时用
  - Android：`-android-arm64.apk`（约 22 MB，2017 年以后的手机）、
    `-android-armv7.apk`（约 20 MB，32 位老机器），原来一个 63 MB
- 「检查更新」按本机架构选对应的 macOS 包，不会再在 Apple 芯片上下 Intel 包

### 修复

- 拆分后校验更严：单架构包必须比通用包小、主程序与 App/FlutterMacOS 框架架构必须对得上，
  对不上就让打包失败
- 切架构时删掉只给 Intel 用的 Swift 运行时 dylib（约 11 MB），arm64 包不再背这坨

### 工程

- 新增 `tools/thin-app.sh`：一次通用构建，按需切出单架构 `.app` 并重新 ad-hoc 签名
- `tools/make-dmg.sh` 支持架构后缀；`.app` 名字强制与源一致（改名会装出第二个应用）
- 发版检查四平台资产改成按架构文件名判断；Release 正文的安装说明按架构重写
- 自建 F-Droid 仓库改取 arm64 APK，versionCode 改从 APK 读取（拆包后带架构位）
- 新增按架构选包的测试 5 例

## [0.4.14] - 2026-12-26

### 新增

- 桌面端「能点的地方就显示手型指针」：侧栏、卡片、列表行、按钮、勾选框、
  开关、单选、「我的一天」的完成勾选，鼠标移上去不再是箭头，
  按项目设计令牌统一（`DeckCursor.click` / `DeckCursor.grab`）

### 修复

- 「我的」页把通知从「同步」组挪到「外观、语言」这组设置里：
  通知只改本机提醒策略，属于设置项
- 「检查更新」不会再因为最新发布没带 macOS 包而装不了：
  打包机现在每次都把 `.dmg` 与 `.sha256` 传到 Release 上，
  检查更新的目标始终是「最新发布」，不会往旧版本回退

### 工程

- CI 跟上 Flutter 3.50.4：之前 workflow 里还钉在 3.22.1，
  打包机拉不动 material_ui，Release 只剩 APK、没有 macOS 包
- 发版流水线加固，确保每次都有 macOS 包：
  已存在 Release 但没有 `-macos.dmg` 时照样重打包（不再因为 tag 有 release 就跳过）、
  静态检查与测试不阻断打包（失败在 ci.yml 里红）、
  dmg 额外备份一份到 workflow artifact、打包后校验体积下限
- GitHub Release 正文改成从 CHANGELOG.md 生成（`tools/release-body.sh`），
  发布页先列这一版的变更，安装方式放最后，各平台共用同一份正文
- 补测试：`test/desktop_cursor_test.dart`（主题光标 + 真实悬停读系统光标）、
  检查更新的三例（有新版 / 已最新 / 没带包就报错、不回退）、
  「我的」页通知分组顺序

## [0.4.13] - 2026-12-26

### 新增

- 看板里的卡片右下角显示负责人头像：认领人只有一个也照样显示，
  多人时头像叠着排在卡片右下角，超过 4 个收成「+N」，
  鼠标停在头像上能看到是谁；头像取 Nextcloud 的真实头像，
  取不到就退回外强调色字母块，不会因为头像加载失败影响卡片

### 修复

- 无

### 工程

- 卡片磁贴的负责人头像只订阅一次看板成员表（按列取、往下传），
  不给每张卡各开一个请求
- 补 `test/card_assignee_avatar_test.dart`：单人显示、多人叠放且贴右下角、
  超过 4 人收成「+N」；懒加载测试补上成员表的 override，避免真的发网络请求

## [0.4.12] - 2026-12-26

### 新增

- 无（界面与 0.4.11 完全一致）

### 修复

- 无

### 工程

- 按 Flutter 3.50 的方向把 Material / Cupertino 从 SDK 包切到独立包
  `material_ui` / `cupertino_ui`：70 个文件换成新 import，
  Material、Cupertino 的本地化 delegate 也跟着换成独立包里的实现
  （`GlobalWidgetsLocalizations` 仍在 SDK 的 flutter_localizations）
- 分析器 info 从 179 条降到 102 条，0 error / 0 warning，
  之前的 68 条 material 弃用提示全部消失
- 「关于 → 第三方组件」清单按新依赖重新生成（多了 material_ui、cupertino_ui，
  共 19 个），生成脚本改成按实际 pub 缓存目录找包，
  走镜像源时也能正确读到仓库地址和协议
- 顺手清掉 6 条测试与代码里的小问题（重复的 catch 分支、try 里漏 await、
  测试里没用的 import 和参数）

## [0.4.11] - 2026-12-26

### 新增

- 无（本次为底层升级，功能与 0.4.10 一致）

### 修复

- 无

### 工程

- Flutter SDK 升级到 3.50.4（Dart 3.14.4），并适配新 SDK 的 API 变化：
  透明度统一改用 `withValues(alpha:)`、页面返回拦截改用 `onPopInvokedWithResult`、
  开关色值改用 `activeThumbColor`，分析器 0 error / 0 warning
- Android 构建链升级：Gradle 9.5、AGP 9.3、Kotlin 2.4，compileSdk / targetSdk 提到 36
- **Android 最低版本从 7.0 以前的 API 21 提到 Android 7.0（API 24）**：
  Android 5.x / 6.x 设备将无法安装本版本及之后的更新，仍可继续用 0.4.10
- 打开 core library desugaring（flutter_local_notifications 的硬性要求），Java / Kotlin 目标统一到 17
- 数据库仍用系统自带 SQLite，不在安装包里塞 libsqlite3，F-Droid 可继续纯源码构建
- 登录页 golden 基线按新引擎的字体渲染重新生成

## [0.4.10] - 2026-12-25

### 修复

- 服务器或前置网关出错（502 Bad Gateway、503、504）时，不再把网关的原始报错
  甩到界面上，改成「服务器暂时不可用（502），过一会儿再试」这类能看懂的话，
  并保留状态码方便排查
- 断网或服务器 5xx 时，有本地缓存的页面照常打开（看板清单、看板列与卡片、
  评论），只在顶部同步条写一句「离线 / 服务器不可用 · 显示本地缓存」

## [0.4.9] - 2026-12-25

### 新功能

- 「我的」新增「未读评论」：按未读条数从多到少列出有未读评论的卡片，点开直达
  卡片详情；看板里那张卡的数字也会变色，一眼看出哪几张有新评论
- 划掉通知会真的从服务器删掉，不再只是本地消失、下次同步又冒出来
- 同步时一次把看板的列和卡片都取回来（`details=true`），进看板不用再等一轮
- 打开看板会在服务端登记在线状态（离开自动注销），别人在网页端能看到你正在看
  这块板

### 变更

- 刷新走 ETag 条件请求：服务端说「没变」（304）就直接用本地那份，省流量也更快；
  ETag 记在本地库里，重启后仍然有效

## [0.4.8] - 2026-12-25

### 新功能

- 看板设置：能建、改名、删标签，颜色按 Nextcloud Deck 的调色板选
- 看板成员与权限：设置页里能看到成员和各自角色，卡片上按服务端给的权限决定
  哪些操作可见，避免出现点了才报错的按钮

### 变更

- 「反馈与建议」只保留 GitHub 一条通道：正文（附版本、平台、主题）预填进新建
  issue，不方便登录 GitHub 的可以「复制内容」粘到别处
- 去掉「提交到我的 Deck」：那条路会把反馈写成**用户自己**服务器上的看板卡片，
  开发者根本收不到，用户白填一遍
- 「我的一天」和「到期」回到同一套列表骨架：去掉了外层的重复内边距，行缩进
  与其它页面一致

### 修复

- 列表行右侧摘要贴箭头右对齐，不再浮在中间

### 工程

- Windows 桌面端出可静默安装的安装包（Inno Setup，按用户安装、不弹 UAC），
  Release 里同时给 zip 和 setup.exe；为后续上架 winget 铺路
- 打包脚本兼容 PowerShell 7：sqlite3.dll 的下载链接改成从下载页正则提取
- CI 的 Windows 作业迁到 windows-2022（Flutter 3.22 依赖 VS2019 工具链）
- 安装包冒烟测试进 CI：静默安装 → 校验 exe 与 sqlite3.dll → 读卸载注册表 →
  静默卸载

## [0.4.7] - 2026-12-24

### 修复

- 英文界面「我的」里的格子标题不再被右侧摘要挤成「Not…」：标题最多两行，
  摘要让出宽度；中文界面不受影响

### 工程

- 新增手机截图生成脚本 `tools/screenshots/`：用真实的界面代码在手机尺寸下渲染
  （中文 / 英文各一套，1170×2532），F-Droid 的 phoneScreenshots 由它产出
- 两套商店截图重做：看板、我的一天、通知、到期、我的；之前的英文目录里放的是
  手机型号各异的旧版界面，内容与 0.4.x 的实际界面不一致

## [0.4.6] - 2026-12-24

### 体验

- 回收站挪到侧栏「通知」下面，和「我的一天」「通知」并成同一组跨看板入口
- 电脑端点回收站只换右侧内容，左侧侧栏一直挂着，不用再按返回退出来
- 回收站在侧栏里和选中的看板一样高亮，一眼能看出自己停在哪一页
- 手机仍是从抽屉进回收站，系统返回键回到看板

### 工程

- `PanelView` 增加 `trash`，回收站从 Navigator push 的整页（`BoardTrashPage`）
  改成右侧面板视图（`BoardTrashView`），宽屏走 `_WideSplit`、窄屏进 `IndexedStack`
- 回收站没打开过就不挂载（`boardTrashMountedProvider`），启动时不白拉一次服务器回收站
- 侧栏与回收站视图的用例改成断言面板切换、三个入口的先后顺序、未登录时的提示

## [0.4.5] - 2026-12-22

### 新增

- 「关于」页显示服务端版本：Nextcloud 与 Deck 各自的实际版本（例如 35.0.4 / 1.19.3）
- 版本取不到时如实写「未获取」（老服务端没暴露、离线、权限不足），不猜；没有登录
  账号时这两行不出现

### 工程

- `DeckClient.fetchServerVersions()` 从 `/ocs/v2.php/cloud/capabilities` 同时取
  `version.string` 与 `capabilities.deck.version`，缺前者时用 major.minor.micro 拼
- 新增 `serverVersionsProvider`（会话内缓存）与解析 / 关于页三态的用例

## [0.4.4] - 2026-12-22

### 体验

- 许可协议页打开不再卡：本应用的 AGPL 全文先显示，各包条文随后流式追加，只渲染
  看得见的那几屏
- 单个组件的许可页按包名缓存，翻回来是秒开

### 修复

- 许可协议页原来把两百多条条文一次性布局，点开后卡几秒；改成懒构建的列表

### 工程

- `LicensesPage` / `PackageLicensePage` 改为 StatefulWidget，全文按约 1400 字切片
  走 sliver 懒渲染；`licensesFor` 增加按包名缓存

## [0.4.3] - 2026-12-22

### 体验

- 「关于 → 第三方组件」只列 pubspec 直接引用的生产依赖（17 个），不再把被间接带入的
  几十个包一起摊出来
- 说明改成明确写清「只列直接依赖，协议原文仍可离线查看」

### 工程

- `tools/gen_third_party.dart` 改为按 `pubspec.lock` 里 `dependency == direct main` 过滤

## [0.4.2] - 2026-12-22

### 体验

- 「我的」菜单重新分成三组：通知、同步 ｜ 外观、语言 ｜ 反馈与建议、请我喝咖啡、关于，
  组间留出间距
- 「通知」提到第一组最上面，找设置不用先往下翻

### 工程

- 菜单用例改成校验三组的分组与组间距

## [0.4.1] - 2026-12-22

### 体验

- 回收站入口搬到侧栏底部：桌面分栏和手机抽屉都在看板列表下面这一条，删完看板直接
  从侧栏进去恢复
- 看板区头部原来那颗垃圾桶图标去掉，入口只剩一个；「我的」页不再重复放
- 手机上从抽屉点回收站会先收起抽屉再进整页，新页面不被遮罩压住

### 工程

- 新增 `tools/step-timer.sh`：给构建步骤计时，`--report` 按耗时倒序列出
- 补 `test/sidebar_trash_test.dart`，同步更新「我的」相关用例

## [0.4.0] - 2026-12-22

### 新增

- Windows 与 Linux 桌面版：窗口位置记忆、托盘图标、跟随系统主题，三平台同一套交互
- Windows 提供 x64 zip（解压即用，内置 sqlite3.dll）；Linux 提供 .deb，用 apt 安装升级

### 体验

- 应用内自更新只在 macOS 出现，Windows / Linux 走各自的安装渠道，不再显示点了没反应
  的入口
- 通知设置里的「打开系统通知设置」在 Windows 上直接跳到系统通知页
- 托盘图标在 Windows / Linux 改用彩色图标（macOS 仍用随主题变色的模板图）

### 说明

- Windows 暂不支持本地到期提醒：可用的通知插件版本还没实现 Windows。服务器通知与
  「到期视图」不受影响，通知设置页会写明这一点

### 工程

- 新增 `tools/make-deb.sh` 与 `tools/prepare-windows-bundle.ps1`
- CI 增加 Windows 与 Linux 的编译检查，Release 流程增加 deb 与 windows zip 产物

## [0.3.4] - 2026-12-22

### 体验

- 看板回收站改成独立页面：整屏列表、标题栏可刷新、点返回回「我的」
- 回收站里的看板名完整换行，长名字也不会认错是哪一块
- 恢复成功后给一句「已恢复「某看板」」的提示

### 工程

- 弹窗实现整体换成 `BoardTrashPage`，旧文件删除；用例改成断言「跳页 + 能返回」

## [0.3.3] - 2026-12-22

### 体验

- 「我的」菜单分成两组：同步、外观、语言一组（常调的偏好），通知、看板回收站、反馈、
  赞赏、关于一组，中间留出组间距

### 工程

- 补一条按位置校验分组和组间距的界面测试

## [0.3.2] - 2026-12-22

### 修复

- 「我的一天」「到期视图」和搜索结果里的卡片标题不再截成一行加省略号，长标题在手机上
  整段换行
- 看板回收站的卡片标题放宽到两行，恢复前能认清是哪张

### 工程

- 补两条按手机宽度跑的用例，验证标题真的折行，而不是只把 `maxLines` 删掉了事

## [0.3.1] - 2026-12-22

### 新增

- 「我的 → 通知」独立成页：到期提醒、服务器通知从「外观」搬到这里，手机和桌面共用
  同一套设置
- 应用内未读提示可选「数字 / 红点 / 不提示」，侧栏、通知页标题的角标跟着变
- 应用图标角标接到系统：macOS 在 Dock 图标上显示未读数，关掉开关立刻清零
- 通知设置页加了「系统设置」入口，一键跳到系统的通知权限页

### 修复

- 钥匙串迁移只带回语言和主题，会顺手把到期提醒等偏好清掉

### 工程

- 新增 `deck/system` 通道承载 Dock 角标与系统通知设置页；Android 各家启动器角标不一，
  如实返回不支持，界面不放假开关
- `DeckSettings` 增加 `badgeStyle`、`appIconBadge`，JSON 往返与老配置缺键都有覆盖

## [0.3.0] - 2026-12-22

### 新增

- 通知列表：侧栏「我的一天」下面新增「通知」，把服务器推来的通知留在应用里，系统横幅
  划掉、断网、换设备之后还能回来翻；未读条数显示在侧栏角标和页面标题上
- 点一条通知：认得出卡片的直接跳到那张卡，认不出的按通知里的链接用浏览器打开；按天
  分组，未读标题加粗
- 左滑删除单条，「全部已读」清红点，下拉或点刷新立刻向服务器补拉
- 列表最多留最近 100 条，已读状态按「服务器 + 账号」本地分开存，切账号不会串

### 体验

- 「我的 → 外观」里关掉「服务器通知」时，页面顶部说明原因，历史记录照样能看

### 工程

- 通知拉取新增 `onFeed` 回调，首次同步那批历史通知记为已读，不刷屏

## [0.2.9] - 2026-12-22

### 新增

- 「关于 → 第三方组件」：列出随应用一起分发的开源包（当时 84 个），每个包显示版本、
  协议名称和点得开的仓库地址
- 许可协议改成应用内本地查看：AGPL 全文和所有第三方包的条文都打包在应用里，断网也能读

### 修复

- dbus 的 MPL-2.0 之前被误认成 GPL-3.0，改按正式标题判断
- 组件许可文本读不出来时给出说明，不再一直转圈

### 工程

- 新增 `tools/gen_third_party.dart`：从 `pubspec.lock` 与 pub 缓存生成组件清单

## [0.2.8] - 2026-12-22

### 修复

- macOS 每次启动都弹「Deck Desktop.app 想访问其他 App 的数据」：去掉沙盒之后，启动时
  的老数据搬迁会去读旧的沙盒数据目录，非沙盒进程碰别家容器就会被系统追问。现在搬过
  一次就留记号，当前位置已有账号的直接跳过，只有真从沙盒版升上来、还没搬过的用户会
  被问一次

### 工程

- 补搬迁逻辑单测：有记号 / 已有账号两条路径都不再访问旧容器

## [0.2.7] - 2026-12-22

### 新增

- 时间线（甘特）视图：看板标题栏的视图按钮三档轮换（看板 → 到期 → 时间线），每列一条
  泳道，卡片按到期日画成条；今天有竖线标出，周末淡底，月度分隔标了年月，横向拖就能看
  完整段时间
- 没有到期日的卡片不硬塞进时间线，单独列在下面，点了照样进卡片详情

### 修复

- 手机上进了「我的一天」以后切不出去：从抽屉里点任何一块看板，面板都还停在原来那页。
  现在点看板会同时选中看板并切回看板视图

### 工程

- 新增时间线布局的纯逻辑单测与两种屏幕宽度的渲染测试

## [0.2.6] - 2026-12-22

### 修复

- 「我的」页面里只有真正会进下一级的格子才显示右箭头
- 跳浏览器的两个格子（仓库、协议）改用「在新窗口打开」图标，和「进下一级」区分开

### 工程

- 新增 2 个针对箭头语义的界面测试

## [0.2.5] - 2026-12-22

### 新增

- 赞赏页的收款码可以存到本地了：点「保存收款码」弹出系统的保存位置，手机上存到你选的
  文件夹，桌面上存到选定的路径

### 体验

- 保存过程有「保存中…」状态，失败会明确提示原因，主动取消不当作错误

### 工程

- 存图走系统文件选择器的另存为，而不是写应用私有目录；测试补上保存按钮的断言

## [0.2.4] - 2026-12-22

### 新增

- 「我的」页面底部新增「请我喝咖啡」：一张赞赏收款码，手机扫码即可。页面上写明赞赏纯
  自愿，不解锁任何功能、不改变应用里的任何东西

### 工程

- 收款码作为本地资源随包分发（APK 只多约 100KB），断网也能打开，不依赖外部链接

## [0.2.3] - 2026-12-22

### 新增

- 侧栏新增「我的一天」：把逾期、今天到期、指派给你的卡片摊在一个列表里，分「已逾期 /
  今天到期 / 指派给我」三组，按到期排序；可以在列表里直接勾选完成，点一条进卡片详情
- 「我的一天」带角标，显示今天还有几条要处理
- 看板列表整体下移，给「我的一天」让出位置

### 体验

- 桌面端侧栏常驻：点「我的一天」只有右侧内容在换，点侧栏里任一一块看板就回到看板视图
- 手机上一个抽屉供所有页面共用，「我的一天」里点左上角列表按钮也能唤出
- 「我的一天」的数据先问服务器、失败退回本地缓存，断网时不会白屏
- 隐藏的页面不再后台跑动画；没有保存应用密码时头像改用首字母色块

### 工程

- 新增 6 个「我的一天」分组规则的单测

## [0.2.2] - 2026-12-22

### 新增

- 点到期提醒直达卡片：通知带上「看板:卡片」，点开时切到那块板并打开卡片，
  进程被通知拉起的冷启动也一样
- 附件可就地预览：整行可点，图片与纯文本直接看，其它类型保存到本机并给出路径。
  取字节走带认证的 v1.1 `display`，分享挂上来的 `file` 附件也能打开

### 修复

- 上传附件返回 405：`/cards/{id}/attachments` 在 Deck 1.19 上已经没有 POST 路由，
  改走 v1.1 的板/列/卡路径

### 构建

- Android release 接入正式签名（keystore 在仓库外，本地读 `key.properties`，
  CI 读 secrets），不再用 debug 签名发版

## [0.2.1] - 2026-12-22

### 修复

- Android 启动闪退：`androidx.window` 的
  `NoSuchMethodError: addWindowLayoutInfoListener`。根因是 core library
  desugaring 把 `java.util.function.Consumer` 改写成 `j$.util.function.Consumer`，
  系统里的 `androidx.window.extensions` 认不出，于是启动即崩。关掉 desugaring，
  通知插件在 Android 8.0 以下改为不排（低版本本来也没有通知渠道）

## [0.2.0] - 2026-12-21

### 变更

- 看板列表过滤回收站：Deck 删看板是软删除，`/boards` 仍返回带 `deletedAt`
  的记录，不过滤的话删完刷新又出现
- 删看板的确认文案改成「移入回收站」，不再是「无法撤销」

- 附件列表改走 API v1.1：v1.0 的接口会把分享挂载的 `file` 附件过滤掉，
  从网盘挂上去的文件在应用里看不见
- 本地数据库换成系统 SQLite：Android 走 `sqflite` 平台通道，桌面与测试走
  `sqflite_common_ffi`，APK 里不再带 `libsqlite3.so`（体积少 2.2MB），
  F-Droid 也能纯源码构建；SQL 同步改成老系统也认的写法（`INSERT OR REPLACE`）
- 补 F-Droid 素材：`fastlane/metadata/android/{en-US,zh-CN}` 描述、图标、changelog，
  以及 `tools/fdroid/` 里的 fdroiddata 构建元数据草稿

- 本地缓存与离线队列从一堆 JSON 文件换成单账号一个 SQLite 库（`cache.db`）：
  缓存和队列一个事务写完，卡片按行摊平并带到期日索引，为后续搜索 / 到期视图打底
- 升级时自动把旧的 `boards.json` / `board-N.json` / `comments-N.json` / `queue.json`
  导入新库，成功导入的文件改名为 `.bak` 保留
- 应用密码改为随配置保存，不再走系统钥匙串（自签构建每次启动都要授权）
- 库结构 `PRAGMA user_version` 升到 2：升级时补建 `failed_ops`，老库不用手动处理

### 新增

- 看板回收站：侧栏「看板回收站」列出服务器回收站里的看板（按删除时间倒序），
  一键恢复（`POST /boards/{id}/undo_delete`），列和卡片都原样回来
- 到期提醒：把缓存里「有到期日、未完成」的卡片排成本地通知；只选了日期的
  卡片在当天 9:00 提醒，设置页可关闭，关掉会清空已排的通知
- 到期视图：整块看板的卡片按「已逾期 / 今天 / 明天 / 本周 / 更晚 / 无期限」归组，
  跨列看清该干什么；点一行直接开卡片详情
- 筛选条：按标签（可多选）和负责人过滤，列视图与到期视图共用同一套条件，
  同类取「或」、跨类取「且」
- 附件可以从网盘选：用 WebDAV 浏览 Nextcloud Files，挑中的文件以 Deck 分享
  （`share_type=12`）挂到卡片上，引用原件、不复制字节，也不占 Deck 空间
- 持久化的失败队列：服务器拒绝的写操作（版本冲突、卡片已被删等）连同原因
  落到 `cache.db` 的 `failed_ops` 表，跨重启可见；用户可逐条选「重试（用我的版本）」
  或「丢弃（用服务器版本）」，库结构升到 v2
- Android 支持：`android/` 平台工程、清单权限、自适应图标，窄屏下左侧看板列表收进抽屉
- 窄屏底部标签栏：一级入口「看板」「我的（账号与设置）」，切标签时看板不被重建
- 手动强制同步：顶部按钮和设置页「同步」分组，先补发离线写操作、再把看板清单与
  当前看板整份从服务器拉一遍，同步中按钮转圈并挡住重复点击
- 设置页在移动端隐藏「检查更新」（更新只针对桌面安装包）

### 移动端

- 列宽跟着屏宽走（屏宽 86%，上限 320），右侧留出下一列的边；手机上一列能读完
- 触屏改用长按拖动卡片 / 列，普通滑动恢复成滚动列表
- 卡片详情在窄屏整页打开（带系统返回手势），桌面仍是对话框
- 设置页窄屏左右留白 16、隐藏重复的「返回看板」；系统返回键先收抽屉 / 退设置页
- 顶部内容避开状态栏与刘海，状态栏和手势条图标颜色跟随亮暗主题
- 图标按钮在触屏上热区从 26px 放大到 32px；触屏不常显横向滚动条

### 修复

- 删除看板后侧栏仍显示且可点击
- Android 上看板一直是空的：系统没有 `libsqlite3.so`，缓存库打不开；改为随包带库，
  并在库不可用时降级为纯在线模式，不再拖垮看板页
- 去掉 `flutter_secure_storage` 依赖（密码早已随配置明文保存），少一个原生插件

## [0.1.0] - 2026-12-18

首个公开版本。

### 新增

- 看板 / 列 / 卡片 / 标签的完整读写，跟随 Deck 自己的数据模型
- 卡片拖动：跨列移动、列内排序；列头拖动改列顺序
- 卡片详情四个选项卡：详情、附件、评论、活动
- Nextcloud Login Flow v2 登录（服务器下发应用密码），也支持手动填应用密码
- 多账号：同实例多用户 / 多实例并存，侧栏一键切换，各自记住上次打开的看板
- 本地优先：看板缓存秒开、离线可读可写、联网自动补发
- 窗口尺寸位置持久化，跟随系统 / 亮色 / 暗色三档主题
- 托盘图标快速唤出窗口
- 应用密码写入 Keychain，不可用时回退到本地文件并提示
- `tools/mock-nextcloud.mjs`：本地假 Nextcloud，无服务器也能开发

### 发布物

- Release 附 `Deck-Desktop-<版本>-macos.dmg`（Universal，含 Applications 快捷方式与首次打开说明）
  与 sha256；由 `tools/make-dmg.sh` 生成，本地与 CI 走同一条命令

### 修复

- 卡片拖动后「跳回原位」：Deck 的 reorder 接口要求目标列写在路径里，body 里的 `stackId` 无效
- 卡片保存报 400：更新接口的必填参数 `owner` 之前漏了
- 标签勾选不生效：Deck 的卡片 PUT 不认 `labels`，改走 `assignLabel` / `removeLabel`
- 列排序 405：改走不带 `api/v1.0` 前缀的老路由
- 连点同一个看板时列表与卡片闪一下：设置写盘导致客户端实例重建，改为值相等 + 实例缓存

[0.4.8]: https://github.com/ianzhi/nextcloud-deck-desktop/compare/v0.4.7...v0.4.8
[0.4.7]: https://github.com/ianzhi/nextcloud-deck-desktop/compare/v0.4.6...v0.4.7
[0.4.6]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.4.6
[0.4.5]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.4.5
[0.4.4]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.4.4
[0.4.3]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.4.3
[0.4.2]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.4.2
[0.4.1]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.4.1
[0.4.0]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.4.0
[0.3.4]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.3.4
[0.3.3]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.3.3
[0.3.2]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.3.2
[0.3.1]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.3.1
[0.3.0]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.3.0
[0.2.9]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.9
[0.2.8]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.8
[0.2.7]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.7
[0.2.6]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.6
[0.2.5]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.5
[0.2.4]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.4
[0.2.3]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.3
[0.2.2]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.2
[0.2.1]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.1
[0.2.0]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.0
[0.1.0]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.1.0
