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

- 数据层严格贴 Deck 的字段名（`stackId`、`duedate`、`lastModified`），不做业务化包装。
- 写操作统一走 `DeckActions`（`lib/src/state/providers.dart`），
  本地优先：先改缓存 + 入队，再尝试 flush；离线新建用负的临时 id。
- 颜色一律从 `DeckPalette` 取，不要在 widget 里写死色值 —— 它有两套（亮 / 暗）。
- 字号、间距、圆角、阴影从 `lib/src/ui/design/tokens.dart` 取（`DeckType` / `DeckSpace`
  / `DeckRadius` / `DeckShadow`），不要在 widget 里写 `fontSize: 11.5` 这种数字。
- 卡片表面、输入框、按钮、分区、列表行用 `lib/src/ui/design/components.dart` 里的
  `DeckSurface` / `DeckField` / `DeckButton` / `DeckSection` / `DeckListTile`，
  不要各自拼 `BoxDecoration` 和 `InputDecoration`。要改全站风格，改这两个文件就够了。
- 注释只写「为什么」，不写「做了什么」。

## 本地数据与版本迁移

本地数据分三层，能不能丢的等级完全不同：

| 层 | 位置 | 内容 | 丢了会怎样 |
| --- | --- | --- | --- |
| 配置 | SharedPreferences（macOS 在 `~/Library/Preferences/com.ianzhi.flutterNcDeck.plist`） | 账号、当前账号、主题、窗口尺寸 | 用户要重新登录，**必须迁移** |
| 密钥 | 系统钥匙串，条目 `deck.appPassword.<accountId>` | 应用密码 | 用户要重新登录 |
| 缓存 | `<Application Support>/deck-cache/<account>/` | 看板、卡片、评论副本 + 离线操作队列 | 只是服务器数据的副本，**可以整块重建** |

版本号存在 `nc_deck_data_version`，由 `lib/src/core/schema_migrations.dart` 里的迁移链
在启动时按顺序执行（`main()` 里跑在配置层读数据之前）。当前 `deckDataVersion = 3`：

1. `0 → 1` 老的单连接配置（`nc_deck_config_v1` / `v2`）转成账号列表 `nc_deck_settings_v3`
2. `1 → 2` 配置里的明文应用密码搬进钥匙串，成功后从 plist 抹掉
3. `2 → 3` 旧缓存（没有 `deck-cache/meta.json` 或格式版本更老）整块删除重建，写入格式标记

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
