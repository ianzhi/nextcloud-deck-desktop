# 参与开发

这个项目是自用工具长出来的，结构简单，欢迎直接改。

## 本地跑起来

```bash
flutter pub get
node tools/mock-nextcloud.mjs      # 另开一个终端，假 Nextcloud 在 :8899
flutter run -d macos
```

设置页填 `http://127.0.0.1:8899`，点「用浏览器登录」，浏览器里点一下授权即可。
假服务器里有两个账号（`ianzhi` / `bob`），可以用来验多账号切换。

### Android

```bash
flutter run -d <设备 id>            # 手机开 USB 调试，或启动模拟器
flutter build apk --release         # 产物在 build/app/outputs/flutter-apk/
```

需要 Android SDK（compileSdk 34）与 JDK 17。几个只跟移动端有关的点：

- `lib/src/core/platform.dart` 是平台判定的唯一入口。托盘、窗口尺寸持久化、自更新
  这些只在桌面存在的功能，都要先问 `isDesktopPlatform`，别直接调 `window_manager`。
- 本地缓存：Android / iOS 走系统 SQLite（`sqflite` 平台通道），桌面与测试走
  `sqflite_common_ffi`。APK 里不带 `libsqlite3.so`，F-Droid 的源码构建与二进制扫描
  都能过；也正因为用的是系统库，SQL 要保持兼容老版本（别用 `ON CONFLICT ... DO UPDATE`
  这类 3.24 以后才有的语法，用 `INSERT OR REPLACE`）。
- 清单里开了 `usesCleartextTraffic`，因为自建 Nextcloud 常在内网 `http://` 上。
- Release APK 现在用调试签名（`signingConfig = debug`），只够自己装；上架或正式分发
  请补一份 keystore 并在 `android/app/build.gradle` 里换掉。

## 提交前

```bash
flutter analyze lib     # 不能有 error
flutter test            # 全绿
```

测试分两层：`test/*_test.dart` 里的纯逻辑测试（模型、客户端的请求体、
离线队列、账号切换）与少量组件测试（拖拽、列排序、主题）。改协议层时，
新行为请补一条断言请求路径 / body 的用例 —— 这个项目一半的坑都是
「接口返回 200 但什么都没变」，只能靠断言请求本身来防回归。

## 代码约定

- 文件放哪：先按层（`design` / `widgets` / `features` / `pages` / `util`），业务组件再按域分子目录，
  import 一律用 `package:flutter_nc_deck/...` 绝对路径。分层与判断规则见
  [docs/LAYOUT.md](docs/LAYOUT.md)。
- 数据层严格贴 Deck 的字段名（`stackId`、`duedate`、`lastModified`），不做业务化包装。
- 写操作统一走 `DeckActions`（`lib/src/providers/providers.dart`），
  本地优先：先改缓存 + 入队，再尝试 flush；离线新建用负的临时 id。
- 颜色一律从 `DeckPalette` 取，不要在 widget 里写死色值 —— 它有两套（亮 / 暗）。
- 字号、间距、圆角、阴影从 `lib/src/ui/design/tokens.dart` 取（`DeckType` / `DeckSpace`
  / `DeckRadius` / `DeckShadow`），不要在 widget 里写 `fontSize: 11.5` 这种数字。
- 卡片表面、输入框、按钮、分区、列表行用 `lib/src/ui/design/components.dart` 里的
  `DeckSurface` / `DeckField` / `DeckButton` / `DeckSection` / `DeckListTile`，
  不要各自拼 `BoxDecoration` 和 `InputDecoration`。要改全站风格，改这两个文件就够了。
- 界面文案一律走 `lib/src/i18n`：widget 里用 `context.s.xxx`，core/state 层用
  `DeckStrings.current.xxx`。新增文案先在 `DeckStrings` 加 getter，再补 `strings_en.dart`
  与 `strings_zh.dart` 两处实现；不要在界面里写中文字面量。
- 语言按系统语言选：中文走中文，其余一律英语（`DeckStrings.resolve`），没有构建步骤。
- 注释只写「为什么」，不写「做了什么」。
- 界面怎么做才对（文字层级、页面间距、列表行结构、空态与错误态、提交前自查）
  见 [docs/DESIGN.md](docs/DESIGN.md)，别凭手感改样式。

## 依赖装配：一套 Riverpod

只有一套 DI：**Riverpod 的 provider 图**。谁造对象、缓哪个实例、什么时候释放，
全写在 `lib/src/providers/core.dart`；`lib/src/di/factories.dart` 里只有纯对象
工厂（`LocalStoreFactory` / `DeckClientFactory` / `NextcloudFilesFactory`），
不含注入。

```
secretStoreProvider        钥匙串（只有数据迁移用）
configStoreProvider        配置读写
localStoreFactoryProvider  按账号一个本地库
deckClientFactoryProvider  按账号池化 HTTP 客户端（LRU 4 份）
filesClientFactoryProvider 按账号池化网盘客户端
bootProvider               启动期的沙盒搬迁 + 数据版本迁移（main 先等它）
```

几条约定：

- **不要在页面/控件里 new 这些服务**，也不要再引入第二套容器。要用就
  `ref.read(xxxFactoryProvider)`；`lib/` 里除 `providers/core.dart` 与
  `di/factories.dart` 外不应出现这些类的构造调用。
- 换实现（测试替身、内存钥匙串）就 `override` 对应的 provider，
  `ProviderContainer(overrides: [secretStoreProvider.overrideWithValue(...)])`。
- 需要 IO 的启动初始化放进 `bootProvider`（或它下游的 FutureProvider），
  并且必须早于任何 `SharedPreferences` 访问——`main()` 第一件事就是
  `await container.read(bootProvider.future)`。
- 缓存的实例自己给出释放钩子：`ref.onDispose(factory.reset)`，别指望调用方记得关。

## 本地数据与版本迁移

本地数据分三层，能不能丢的等级完全不同：

| 层 | 位置 | 内容 | 丢了会怎样 |
| --- | --- | --- | --- |
| 配置 | SharedPreferences（macOS 在 `~/Library/Preferences/com.ianzhi.flutterNcDeck.plist`） | 账号（含应用密码）、当前账号、主题、语言、窗口尺寸 | 用户要重新登录，**必须迁移** |
| 密钥 | 系统钥匙串，条目 `deck.appPassword.<accountId>`（**已废弃**，v4 起密码随配置保存） | 应用密码 | v4 的迁移会把它搬回配置并删除旧条目 |
| 缓存 | `<Application Support>/deck-cache/<account>/cache.db`（SQLite） | 看板、卡片、评论副本 + 离线操作队列 | 副本可以整块重建，**离线队列不能** |

版本号存在 `nc_deck_data_version`，由 `lib/src/core/schema_migrations.dart` 里的迁移链
在启动时按顺序执行（`main()` 里跑在配置层读数据之前）。当前 `deckDataVersion = 5`：

1. `0 → 1` 老的单连接配置（`nc_deck_config_v1` / `v2`）转成账号列表 `nc_deck_settings_v3`
2. `1 → 2` 旧缓存（没有 `deck-cache/meta.json` 或格式版本更老）整块删除重建，写入格式标记
3. `3 → 4` 钥匙串里的应用密码搬回配置（拿不到就留空，用户下次登录重填），并删除旧条目
4. `4 → 5` 老的 JSON 缓存（`boards.json` / `board-N.json` / `comments-N.json` / `queue.json`）
   导入同目录的 `cache.db`，导入成功的文件改名成 `.bak` 留着

> 历史上的 `1 → 2`「密码搬进钥匙串」已经废弃（自签构建每次启动都要授权，
> 体验比明文还差），步骤保留但空实现，只占住版本号。

### 缓存为什么是 SQLite

看板快照、评论、离线队列都放在 `<account>/cache.db` 同一个库里：

- 缓存和队列在**一个事务**里写，不会出现「看板改好了、队列没写进去」的半截状态；
- `cards` / `stacks` / `labels` 从快照里摊平成行，带 `due_date` 索引，搜索和到期视图
  不用把全部看板读进内存；
- WAL 模式下进程被杀不会写坏库，排版（migrate schema）走 `PRAGMA user_version`。

库结构版本在 `LocalStore.schemaVersion`（当前 2），加字段就在 `_upgradeSchema` 里
按 `from` 逐级补 `ALTER TABLE` / `CREATE TABLE` 并把版本加一，别改 `_createSchema`
里已有表的历史定义。`test/conflict_test.dart` 里有一条「手搓 v1 老库 → 用当前版本
打开」的用例，可以照着写新的升级测试。

macOS / Linux 走 `sqflite_common_ffi`，同样读系统自带的 libsqlite3，不随包带库；
Windows 的 FFI 需要一份 `sqlite3.dll`，那天再说。

加新迁移的规矩：

- 版本号只加不减，`deckDataVersion` 加一，新步骤追加在 `_steps` 末尾；
- 每一步只处理「上一步到这一步」，必须**幂等**，中途崩溃重跑不能改坏数据；
- 只有「能重建」的缓存允许删，账号和密码永远不许删；
- 数据版本比应用新时（用户装了旧版覆盖新版），迁移一律不执行，界面顶部提示升级；
- 步骤抛异常会停下并把版本号留在原处，下次启动重跑该步；
- 新增步骤要补 `test/data_migrations_test.dart` 的用例（老数据 → 新格式、重复跑、版本超前）。

## 协议相关的坑

改接口调用前先读 README 末尾「一些实现上的坑」。那里的每一条都是拿真实实例试出来的，
照着想当然地改，回来的多半是 405 或者 400：

- 移动卡片：目标列必须在**路径**里，body 里的 `stackId` 会被忽略，`order` 从 0 起
- 更新卡片：`owner` 是必填参数，漏了就是 400
- 标签：卡片 PUT 不认 `labels`，要走 `assignLabel` / `removeLabel`
- 列排序：走不带 `api/v1.0` 前缀的老路由

## 提 PR

- 一个 PR 一件事，标题写清楚改了什么行为。
- 涉及界面的改动，附一张改前 / 改后的截图。
- 涉及协议层的改动，附上真实服务端验证过的说明（版本号 + 哪个接口）。
