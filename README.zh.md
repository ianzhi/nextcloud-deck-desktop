# Deck Desktop

[English](README.md) · **简体中文**

Nextcloud Deck 的**第三方客户端**（Flutter 构建）：macOS、Windows、Linux 桌面版和 Android 版都有了，iOS 还在路上。

它严格照着 Deck 自己的数据模型做 —— 看板 Board → 列 Stack → 卡片 Card → 标签 Label，
不套任何额外的待办方法论，也不自造「今天 / 收集 / 本周」这类概念。用得惯网页版 Deck，
这个客户端就是同一个东西，只是更快、能离线、不用开浏览器标签页。

> 状态：个人自用成熟度。macOS 上功能完整，Windows / Linux 与 Android 都能跑。
> 你如果只是想找一个能用的 Deck 客户端，它够用；想改，欢迎提 issue / PR。

## 功能

| 层级 | 能力 |
| --- | --- |
| 看板 Board | 列表、切换、新建、重命名、删除、归档、在网页中打开 |
| 列 Stack | 横向排列、拖动改顺序、新建、重命名、归档列、删除、横向滚动（普通鼠标滚轮也能滚） |
| 卡片 Card | 新建（回车即建）、拖动跨列 / 列内排序、详情编辑（标题 / 描述 / 到期日 / 颜色 / 标签 / 所属列）、归档、删除、在网页中打开 |
| 卡片详情 | 四个选项卡：详情 / 附件 / 评论 / 活动 |
| 标签 Label | 卡片上的彩色标签、详情里多选（走 `assignLabel` / `removeLabel`） |
| 认证 | Nextcloud **Login Flow v2**：浏览器里点一下授权，服务器直接下发应用密码，不用自己建；也可手动填应用密码兜底 |
| 账号 | 多账号：同一实例多个用户、或多台 Nextcloud 同时登着，侧栏底部一键切换；各自记住上次打开的看板 |
| 本地优先 | 断网可用：缓存和写队列在同一个 SQLite 库里（一个事务写完，崩溃不会只写一半），联网后自动补发 |
| 桌面细节 | 窗口尺寸位置持久化、跟随系统 / 亮色 / 暗色的主题、多语言（中 / 英）、托盘图标快速唤出、应用密码随配置保存（登录一次就记住） |
| 移动端 | 手机 / 平板版：左侧看板列表收成抽屉，列横向滚动，卡片详情仍是四个选项卡 |

## 安装

到 [Releases](../../releases) 下载最新的 `Deck-Desktop-<版本>-macos.dmg`，打开后把
`Deck Desktop.app` 拖到窗口里的「Applications」上就行。

应用是本地签名（未做 Apple notarization），首次打开请右键 →「打开」，
或执行一次：

```bash
xattr -dr com.apple.quarantine "/Applications/Deck Desktop.app"
```

需要 macOS 11+，服务端 Nextcloud 16+ 且装有 Deck 1.x。

### Android

到同一个 Releases 页面下载 `Deck-Desktop-<版本>-android.apk`，在手机上打开安装
（会提示允许浏览器 / 文件管理器安装应用）。要求 Android 5.0+（API 21）。

本仓库 Releases 里的 APK 使用维护者自己的密钥签名：同密钥的新版本可以直接覆盖安装，但不能覆盖 debug 签名的构建（需先卸载）。F-Droid 版本由 F-Droid 从源码自行构建并签名，因此签名与 Release APK 不同。

### Windows

下载 `Deck-Desktop-<版本>-windows-x64.zip`，解压后双击 `flutter_nc_deck.exe`
（首次可能被 SmartScreen 拦一下：更多信息 → 仍要运行）。要求 Windows 10 及以上。
到期本地提醒在 Windows 上暂时没有——我们能用的通知插件版本还没实现 Windows，服务器通知和
「到期视图」都照常。

### Linux

下载 `Deck-Desktop-<版本>-linux-amd64.deb` 安装：

```bash
sudo apt install ./Deck-Desktop-<版本>-linux-amd64.deb
```

需要 GTK3、libsqlite3 和 AppIndicator（`libayatana-appindicator3-1`，托盘图标用）。
GNOME / KDE / XFCE 都能跑。升级走包管理器 `apt`，应用内的自更新仍然只有 macOS 有。

## 隐私与更新检查

应用只连接你登录的 Nextcloud 服务器，不含数据分析、广告、崩溃上报或任何追踪 SDK；
看板内容、账号与应用密码只保存在本机和你自己的服务器上。

**更新检查的实际行为**：目前只有 macOS 版会在启动后访问 GitHub Releases
（`api.github.com` 与安装包下载地址）查询新版本。它只做查询并在设置/关于页提示，
不会弹窗打断，也不会在未经你确认的情况下下载或安装；该请求不携带服务器地址、账号或看板数据。
Windows、Linux 与 Android 版当前不做应用内更新检查（Windows/Linux 通过包管理器更新，
Android 请从 GitHub Releases 或 F-Droid 更新）。仓库、问题反馈、发布页等链接，
只在你主动点击时才交给系统浏览器打开。

## 下载渠道与安装包安全

官方安装包由本项目在 [GitHub Releases 页面](../../releases) 直接发布；除此之外的下载站、
网盘或群文件均非官方渠道，那里的安装包可能被重新打包或植入内容，若非你明确信任的来源请勿安装。
条件允许时请核对签名：Releases 中的 APK 使用维护者密钥签名，macOS 包为本地签名（未公证）。
F-Droid 版本由 F-Droid 从源码独立构建并签名，与 GitHub 包签名不同，属于另一条分发渠道。

## 登录

1. 首次启动就是登录页，填服务器地址（例如 `https://cloud.example.com`）。
2. 点「用浏览器登录」，浏览器里登录 Nextcloud 并点「授权」。
3. 回到应用，授权自动完成，应用密码由服务器生成并保存。

想手动填应用密码也行：Nextcloud →「设置 → 安全 → 创建新的应用密码」。

## 从源码构建

```bash
git clone https://github.com/ianzhi/nextcloud-deck-desktop.git
cd nextcloud-deck-desktop
flutter pub get
flutter build macos --release
open "build/macos/Build/Products/Release/Deck Desktop.app"

flutter build apk --release        # Android，需要 Android SDK 与 JDK 17

flutter build windows --release    # Windows，需要 Visual Studio 2022 + 桌面 C++ 工作负载
pwsh tools/prepare-windows-bundle.ps1 -Version 0.4.0   # 带上 sqlite3.dll 压成 zip

flutter build linux --release      # Linux（GTK3 与 ninja-build）
bash tools/make-deb.sh build/linux/x64/release/bundle 0.4.0 build   # 打成 .deb
```

需要 Flutter 3.22+ 与 Xcode 命令行工具（Android 额外需要 Android SDK 34/35 与 JDK 17）；
Windows 需要 Visual Studio 2022 的「使用 C++ 的桌面开发」；Linux 需要
`clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev libayatana-appindicator3-dev`。

## 开发

```bash
flutter test                   # 单元 / 组件测试
flutter analyze lib            # 静态检查
node tools/mock-nextcloud.mjs  # 本地假 Nextcloud，无需真服务器即可跑通登录与读写
```

`tools/mock-nextcloud.mjs` 实现了客户端用到的全部接口，设置页填 `http://127.0.0.1:8899`
就能走完「浏览器授权 → 应用密码 → 看板 / 列 / 卡片」整条链路。

## 一些实现上的坑（也是这个项目最有价值的部分）

下面几条都是拿真实实例一条条试出来的（接口对不同错误一律回 405，所以只能靠排除法）：

- `GET /boards/{id}` **不包含列和卡片**，列与卡片在 `GET /boards/{id}/stacks`，必须两个接口合并。
- 移动卡片的路由是 `PUT /boards/{b}/stacks/{目标列}/cards/{card}/reorder`，
  **目标列只能写在路径里** —— 路由带 `{stackId}`，框架会用 URL 参数覆盖 body 里的同名值，
  body 里写 `stackId` 完全不生效（接口还返回 200，最容易误判成竞态）。
- `order` 是 **0 起**的序号，不是 1 起。
- 卡片更新接口的必填参数里有 `owner`，缺了直接 400；且它**不认 `labels` 字段**，
  标签只能走 `assignLabel` / `removeLabel`。
- 列排序走的是**不带 `api/v1.0` 前缀**的老路由 `PUT /index.php/apps/deck/stacks/{id}/reorder`，
  带前缀会返回 405。
- 评论在 OCS 命名空间下，活动来自 activity 应用；不匹配的路由 Deck 返回 405 而不是 404。

## 目录结构

```
lib/
  main.dart                     启动：内核 boot → 窗口 → 托盘 → 主题 → 首屏
  src/
    di/deck_kernel.dart          服务提供者：配置 / 本地库 / 客户端 / 数据迁移
    core/
      app_identity.dart         产品名、版本、User-Agent
      login_flow.dart           Login Flow v2（浏览器授权换应用密码）
      config.dart               多账号持久化 + 旧版迁移 + 主题偏好
      deck_client.dart          Deck REST v1.0 客户端（boards / stacks / cards / 评论 / 附件）
      local_store.dart          SQLite 缓存 + 离线写队列（PendingOp）
      models.dart               Board / Stack / Card / Label / Comment / Attachment
      secret_store.dart         Keychain 读写（只用于把老条目迁出来）
    providers/                  Riverpod 提供者，按域分文件（core / board / cards / my_day /
                                notifications / sync / account / actions / ui），只有声明与装配
    state/                      控制器与服务本体：DeckActions、SyncController、CardFilters …
                                （core 层服务从 provider 取，自己只管状态与副作用）
    i18n/                       文案表（DeckStrings + 中英实现 + context.s）
    ui/                         看板视图、卡片详情、设置页、侧栏、主题
    window/shell.dart           窗口与托盘的生命周期
tools/                          模拟服务器、打 dmg、生成图标
tools/mock-nextcloud.mjs        本地假 Nextcloud（两个假账号，无服务器也能开发）
```

## 已知限制

- macOS / Windows / Linux / Android 四个平台都有工程目录；iOS 还需要补。
- Android 通过 `sqflite` 用系统自带的 SQLite（APK 里不带任何 so），并允许明文 HTTP（自建 Nextcloud 常常是内网 `http://`），
  与桌面版行为一致。
- 附件只能查看和删除，**上传要回网页端**：Deck 的附件必须引用网盘里的文件，绕不开文件选择器。
- 成员分配、依赖卡片还没做。
- 未做代码签名公证，macOS 首次启动需手动放行（见「安装」）。

## 路线图

- [x] Windows / Linux（桌面三平台同一套交互，Linux 出 .deb）
- [x] Android（窄屏把看板列表收进抽屉，列横向滚动）
- [ ] iOS
- [ ] 卡片成员分配、依赖卡片
- [ ] 附件上传（选网盘文件）
- [ ] 全局搜索与「到期」视图（Deck 有 `/dashboard/due` 接口）
- [x] 中英双语界面（默认跟随系统语言）

## 许可

[GNU AGPL v3](LICENSE)（`AGPL-3.0-or-later`），与 Nextcloud Deck 本体保持同一许可证 ——
客户端要跟着它的数据模型走，许可证也跟上，改动回馈社区时最省心。

再分发（包括自己改一版发给别人）时，记得保留许可证与版权声明，并把改动同样开源。

## 关于名字与商标

仓库叫 `nextcloud-deck-desktop`，是为了让搜「Nextcloud Deck 客户端」的人能找到它；
应用本身的名字是 **Deck Desktop**，不带 Nextcloud 字样。

本项目是第三方客户端，与 Nextcloud GmbH 没有隶属或背书关系。
`Nextcloud`、`Deck` 是 Nextcloud GmbH 的商标，这里只用于说明「兼容哪个服务」，
不代表官方出品。

## 致谢

- [Nextcloud Deck](https://github.com/nextcloud/deck) —— 数据模型与接口的源头
- [Nextcloud Login Flow v2](https://docs.nextcloud.com/server/latest/developer_manual/client_apis/LoginFlow/index.html)
- Flutter 生态里的 `dio` / `riverpod` / `window_manager` / `tray_manager` / `flutter_secure_storage`
