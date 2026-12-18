# 站点文案（博客页 / 小玩意儿 / Nextcloud 配套服务）

三处发布用。每块给一份 Markdown（可直接粘进 Wordpress 区块编辑器的「Markdown」块）
和一份 HTML（经典编辑器 / 自己写模板时用）。把 `<you>` 换成你的 GitHub 用户名，
`<版本>` 换成实际版本号。

---

## 1. 博客专属页面

建议做成一个固定页面（例如 `/deck-desktop`），挂到导航或「作品」下。

### 标题

```
Deck Desktop：一个给 Nextcloud Deck 用的 macOS 客户端
```

### 简介（页面首段）

```
Nextcloud 的 Deck 是个很好用的看板，但它只有网页版。Deck Desktop 是我给它写的
macOS 客户端：原生窗口、能离线、拖卡片改状态，登录点一下浏览器授权就行。
源码按 AGPL-3.0 开源，Release 里有打包好的 app。
```

### Markdown 版

```markdown
## 它是什么

一个 macOS 上的 Nextcloud Deck 客户端。看板、列、卡片、标签都照 Deck 自己的模型来，
不套任何额外的待办方法论 —— 你在网页版里怎么用，这里就怎么用，只是更快、能离线。

## 主要能力

- **拖动**：卡片跨列、列内排序；拖列头改列的先后顺序
- **详情四页签**：详情、附件、评论、活动
- **登录**：走 Nextcloud Login Flow v2，浏览器里点一下授权，不用自己建应用密码
- **多账号**：同一台服务器的多个用户、或多台 Nextcloud 同时登着，侧栏一键切换
- **本地优先**：断网可读可写，联网自动补发；看板缓存秒开
- **桌面细节**：窗口位置记忆、跟随系统的亮暗主题、托盘图标唤出、密码进 Keychain

## 下载

- [最新版本（Releases）](https://github.com/<you>/deck-desktop/releases/latest)
- 解压后把 `Deck Desktop.app` 拖进「应用程序」。未做 Apple 公证，首次打开右键 →「打开」，
  或执行 `xattr -dr com.apple.quarantine "/Applications/Deck Desktop.app"`。

## 开源

- 仓库：<https://github.com/<you>/deck-desktop>
- 许可证：AGPL-3.0
- 接口笔记：开发中踩的 Deck API 坑都在 `docs/deck-api-notes.md` 里

需要 macOS 11+，服务端 Nextcloud 16+ 并装有 Deck。
```

### HTML 版（经典编辑器用）

```html
<h2>它是什么</h2>
<p>一个 macOS 上的 Nextcloud Deck 客户端。看板、列、卡片、标签都照 Deck 自己的模型来，不套任何额外的待办方法论 —— 你在网页版里怎么用，这里就怎么用，只是更快、能离线。</p>

<h2>主要能力</h2>
<ul>
  <li><strong>拖动</strong>：卡片跨列、列内排序；拖列头改列的先后顺序</li>
  <li><strong>详情四页签</strong>：详情、附件、评论、活动</li>
  <li><strong>登录</strong>：走 Nextcloud Login Flow v2，浏览器里点一下授权，不用自己建应用密码</li>
  <li><strong>多账号</strong>：同一台服务器的多个用户、或多台 Nextcloud 同时登着，侧栏一键切换</li>
  <li><strong>本地优先</strong>：断网可读可写，联网自动补发；看板缓存秒开</li>
  <li><strong>桌面细节</strong>：窗口位置记忆、跟随系统的亮暗主题、托盘图标唤出、密码进 Keychain</li>
</ul>

<h2>下载</h2>
<p><a class="button" href="https://github.com/<you>/deck-desktop/releases/latest">下载最新版本</a></p>
<p>解压后把 <code>Deck Desktop.app</code> 拖进「应用程序」。未做 Apple 公证，首次打开请右键 →「打开」，或执行：</p>
<pre><code>xattr -dr com.apple.quarantine "/Applications/Deck Desktop.app"</code></pre>

<h2>开源</h2>
<ul>
  <li>仓库：<a href="https://github.com/<you>/deck-desktop">github.com/<you>/deck-desktop</a></li>
  <li>许可证：AGPL-3.0</li>
  <li>开发中踩的 Deck API 坑：<code>docs/deck-api-notes.md</code></li>
</ul>
<p>需要 macOS 11+，服务端 Nextcloud 16+ 并装有 Deck。</p>
```

---

## 2. 「小玩意儿」列表条目

列表里一行就够，别写成广告。

### Markdown 版

```markdown
- **Deck Desktop** — 自用的 Nextcloud Deck 桌面客户端（macOS，Flutter）。能离线、能拖卡片，
  登录点一下浏览器授权。→ [了解详情](/deck-desktop) · [源码](https://github.com/<you>/deck-desktop)
```

### 简短版（列表已经很密的时候）

```markdown
- [Deck Desktop](/deck-desktop) — Nextcloud Deck 的 macOS 客户端
```

### HTML 版

```html
<li>
  <strong>Deck Desktop</strong> —— 自用的 Nextcloud Deck 桌面客户端（macOS，Flutter）。
  能离线、能拖卡片，登录点一下浏览器授权。
  <a href="/deck-desktop">了解详情</a> ·
  <a href="https://github.com/<you>/deck-desktop">源码</a>
</li>
```

---

## 3. Nextcloud 配套服务页面条目

这一处读者是「已经在自建 Nextcloud 的人」，重点不是功能列表，而是「为什么不影响你的数据、
怎么装、需要什么版本」。

### Markdown 版

```markdown
### Deck Desktop —— Deck 的桌面客户端

自建 Nextcloud 的人大多装了 Deck，但它只有网页版。这是配套的 macOS 客户端：

- 直接连你自己的服务器，数据只在你和你的 Nextcloud 之间，没有第三方中转；
- 登录走 Nextcloud 官方的 Login Flow v2，应用密码由你的服务器生成，可随时在
  「设置 → 安全」里撤销；
- 断网时照常记录，恢复后自动同步，不会因为网络抖动丢东西；
- 支持多账号：一台机器上同时挂着几个实例或多个用户，切换不用重登。

**要求**：macOS 11+；服务端 Nextcloud 16+ 并装有 Deck 1.x。

**获取**：[下载最新版本](https://github.com/<you>/deck-desktop/releases/latest) ·
[源码与文档](https://github.com/<you>/deck-desktop)
```

### HTML 版

```html
<h3>Deck Desktop —— Deck 的桌面客户端</h3>
<p>自建 Nextcloud 的人大多装了 Deck，但它只有网页版。这是配套的 macOS 客户端：</p>
<ul>
  <li>直接连你自己的服务器，数据只在你和你的 Nextcloud 之间，没有第三方中转；</li>
  <li>登录走 Nextcloud 官方的 Login Flow v2，应用密码由你的服务器生成，可随时在「设置 → 安全」里撤销；</li>
  <li>断网时照常记录，恢复后自动同步，不会因为网络抖动丢东西；</li>
  <li>支持多账号：一台机器上同时挂着几个实例或多个用户，切换不用重登。</li>
</ul>
<p><strong>要求</strong>：macOS 11+；服务端 Nextcloud 16+ 并装有 Deck 1.x。</p>
<p>
  <a class="button" href="https://github.com/<you>/deck-desktop/releases/latest">下载最新版本</a>
  <a href="https://github.com/<you>/deck-desktop">源码与文档</a>
</p>
```

---

## 4. 发布顺序建议

1. 先把仓库推上去、打 `v0.1.0` 标签（Actions 会自动打包挂 Release），确认下载链接可用；
2. 再发博客页（页面里就有下载链接，避免读者点空）；
3. 最后改「小玩意儿」和「Nextcloud 配套服务」两处入口 —— 它们都指回博客页，
   页面以后改文案不用再动这两个列表。

## 5. SEO 小抄（可选）

- 页面 title：`Deck Desktop — Nextcloud Deck 的 macOS 客户端`
- meta description：`Nextcloud Deck 的 macOS 桌面客户端：原生窗口、离线可用、拖动排序、
  浏览器一键授权登录，开源（AGPL-3.0）。`
- 关键词：`Nextcloud Deck 客户端`、`Deck 桌面版 macOS`、`Nextcloud 看板 客户端`、
  `self-hosted kanban client`
- 内链：从「Nextcloud 配套服务」页链到博客页，博客页里链回配套服务页与相关文章。
