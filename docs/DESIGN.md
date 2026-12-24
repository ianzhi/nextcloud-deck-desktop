# 界面设计规范

适用范围：`lib/src/ui/` 下所有视图。目标是一句话——**视图只表达结构，所有数值来自令牌与组件**。

新增页面、改样式、做新行样式之前先读本页；和这里冲突的实现即为待修项，不要以「页面自己看着还行」为理由另起一套。

---

## 1. 唯一的数值来源

| 类别 | 真源 | 说明 |
| --- | --- | --- |
| 颜色 | `lib/src/ui/theme.dart` → `DeckPalette` | 亮/暗两套语义色（`bg`/`surface`/`surfaceHi`/`border`/`text`/`sub`/`faint`/`accent`/`ok`/`danger`），强调色 5 种。语义色随主题切换，禁止直接写 `Color(0xFF…)` |
| 字号 | `design/tokens.dart` → `DeckType` / `DeckText` | 六档字号 + 行高；取样式统一 `DeckText.xxx(color:)` |
| 间距 | `DeckSpace` | 只有 2 / 4 / 6 / 8 / 10 / 12 / 16 / 26 八个值 |
| 圆角 | `DeckRadius` | 4 / 6 / 8 / 10 / 20，四档 + 大容器一档 |
| 阴影 | `DeckShadow` | 只有 `card`、`floating` 两种，且只给真正浮起的元素 |
| 动效 | `DeckDuration` | `fast` 120ms、`normal` 180ms |

**禁止**：`fontSize: 14`、`EdgeInsets.all(7)`、`BorderRadius.circular(13)`、`Color(0xFF2A2A33)` 这类就地手写的数值。历史遗留见到就顺手收进令牌，不要复制到新代码里。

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
| 设置页分组 | `DeckSection` |
| 输入框 | `DeckField` |
| 按钮 | `DeckButton`（`primary`/`secondary`/`ghost`）、`PrimaryButton`（旧页面） |
| 文本标签/计数 | `DeckTag` |
| 分隔线 | `DeckDivider` |
| 图标按钮 | `IconBtn` |
| 到期 / 已完成标记 | `DueChip` / `DoneChip` |
| 标签色点 | `LabelDots` |
| 空态 | `EmptyHint` |
| 错误条 | `ErrorBanner` |

视图里**不再手写** `BoxDecoration(color: surface, border: …, borderRadius: …)`、`InputDecoration(…)`、裸 `ElevatedButton`。找不到合适组件时先补组件，再写页面。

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
- 一组 cell 放进同一张圆角卡（`DeckRadius.lg`）里，行与行之间用 1px `DeckPalette.border` 分隔线，不要每行一张独立小卡。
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
