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
