---
title: 给 Nextcloud Deck 写一个桌面客户端：从 Login Flow v2 到离线队列
slug: nextcloud-deck-desktop-client
tags: [Nextcloud, Deck, Flutter, 桌面应用, API]
summary: 用 Flutter 写一个 Nextcloud Deck 的 macOS 客户端，踩完了 Deck REST API 里最阴的几个坑：目标列必须写在路径里、更新卡片要带 owner、标签根本不在 PUT 里、列排序要走老路由。这篇把排查过程和本地优先的同步设计都记下来。
---

Nextcloud 上的 Deck 是我用得最久的看板：卡片就是一条条待办，标签是分类，列是阶段。
问题在于它只有网页版 —— 挂在浏览器标签页里，切来切去很烦，断网就直接没了。

于是我写了 **Deck Desktop**：一个 macOS 原生窗口客户端，Flutter 构建，用完把源码开了。
这篇不写「怎么装 Flutter」，只写这个过程中真正花时间的部分。

---

## 一、先决定不做什么

很多第三方待办客户端的第一件事，是把数据重新整理成自己的模型 —— 于是你会看到
「今天 / 收集 / 本周 / 待办」这种界面。问题是我在 Nextcloud 里根本没有这些概念，
我的列叫「等触发」「想法池」。

所以这个客户端的第一个原则是：**只做 Deck 已经有的东西**。
看板 Board → 列 Stack → 卡片 Card → 标签 Label，字段名照抄（`stackId`、`duedate`、
`lastModified`），不做业务化包装。

好处很直接：网页版里拖过的卡片，客户端里位置一模一样；以后加功能也不会出现
「客户端的数据模型和服务器对不上」这种要重写一遍的债。

## 二、不引导用户去建应用密码

Nextcloud 的第三方客户端有两种登录法：

1. 让用户去「设置 → 安全 → 创建新的应用密码」，然后复制那串 20 多位的东西粘进来。
2. 走 **Login Flow v2**：客户端打开浏览器，用户在浏览器里点「授权」，服务器直接把
   应用密码交给客户端。

第二种明显更好，用户体验上等于「点一下就好了」，而且用户下次不用记那串密码。
实现只有三步：

```text
POST {base}/index.php/login/v2
  → { login: 授权页地址, poll: { token, endpoint } }

浏览器打开 login，用户登录并授权

POST poll.endpoint  body: {token}
  → 200: { server, loginName, appPassword }
  → 404: 还没授权，继续等
```

两个细节：

- **404 是正常状态**，不是错误。轮询实现里必须自己判断状态码，不能当异常抛出来。
- 授权页上显示的应用名、以及登录后生成的那条应用密码在「设备与会话」里的名字，
  **都来自请求的 `User-Agent`**。不设的话会显示成 `Dio/5.x` 之类的东西，
  用户在自己的安全设置里根本认不出这是谁。所以我单独定义了一个常量：

```text
User-Agent: Deck Desktop/0.1.0 (macOS)
```

## 三、Deck API 的五个坑

官方文档比较粗，很多行为只能看服务端控制器源码（`lib/Controller/*ApiController.php`
和 `appinfo/routes.php`）配合真实环境验证。下面这些都是我实测出来的。

### 1. `GET /boards/{id}` 里没有列

第一次联调我拿到的是一块「有标题、没有列」的空看板，还以为权限有问题。
实际上列和卡片在另一个接口：

```text
GET /boards/{id}          → 看板元数据（title / color / labels / permissions）
GET /boards/{id}/stacks   → 列，每列带 cards
```

必须并行拉两个再按 stack id 合并。

### 2. 移动卡片：目标列只能写在路径里

这个坑值得单独写一段，因为它**返回 200 但什么都没做**。

拖卡片跨列，直觉写法是这样：

```text
PUT /boards/1/stacks/1/cards/8/reorder
body: {"order": 0, "stackId": 2}      ← 想把它挪到第 2 列
```

结果：200，卡片还在第 1 列，只有 `order` 变了。客户端本地先做了乐观更新，
一刷新被服务端覆盖回去 —— 看起来就是「拖过去又自己跳回来」，像是竞态。

真相在控制器签名里：

```php
public function reorder(int $cardId, int $stackId, int $order): DataResponse
```

`$stackId` 来自**路由参数**。Nextcloud 的 AppFramework 会用 URL 上的值覆盖 body
里的同名参数，所以 body 里的 `stackId` 从头到尾没被读过。正确的请求：

```text
PUT /boards/1/stacks/2/cards/8/reorder     ← 目标列在路径里
body: {"order": 0}
```

顺带一个：`order` 是 **0 起**的。同列插入时最好把整列重排成 `0..n-1`，
否则两张卡撞同一个序号，排序结果不稳定（刷新一次换一个顺序）。

### 3. 更新卡片必须带 `owner`

详情页保存一直 400，提示「请求参数不合法」。把 body 里每个字段逐一删掉试，
最后发现是少了一个字段：

```php
public function update(string $title, $type, string $owner, string $description = '', ...)
```

`owner` **没有默认值**，缺了就是 400，而且报错不会告诉你缺的是它。
取值就是卡片 JSON 里的 `owner.uid`。

### 4. 标签不在 PUT 里

同一个接口，body 里传 `labels: [3, 5]` 完全没用 —— 服务端忽略。标签是独立的两条路由：

```text
PUT /boards/{b}/stacks/{s}/cards/{c}/assignLabel   body: {"labelId": 3}
PUT /boards/{b}/stacks/{s}/cards/{c}/removeLabel   body: {"labelId": 3}
```

所以「改卡片」实际上是一次 PUT + N 个标签增删，客户端里要按前后差集算。

### 5. 列排序要走不带 `api/v1.0` 的老路由

```text
PUT {base}/index.php/apps/deck/stacks/{stackId}/reorder   body: {"order": 0}   ✅ 200
PUT {base}/index.php/apps/deck/api/v1.0/stacks/...        ❌ 405
```

以及一个通用的判断习惯：Deck 的路由是 `path + verb` 精确匹配，路径少一段或者方法不对，
返回的是 **405 而不是 404**。所以客户端里不能用 404 判断「服务端不支持这个功能」。

## 四、本地优先：断网也要能用

最先我写的是「缓存 + 同步」，用起来很别扭：离线时界面是灰的，什么都点不了。
后来换成**本地优先**，逻辑变成一句话：**先改本地，再想办法告诉服务器**。

具体做法：

- 所有写操作建模成一个队列元素：

```dart
class PendingOp {
  final String method;      // POST / PUT / DELETE
  final String path;        // 相对 api/v1.0 的路径
  final Map<String, dynamic>? body;
  final bool legacy;        // 少数接口要走不带 api/v1.0 的老路由
  final int? localId;       // 离线新建的临时 id
}
```

- 点「保存」→ 立刻改本地缓存、立刻出界面 → 把 op 入队 → 在线就 flush，离线就留着。
- 离线新建的卡片用**负数临时 id** 占位，服务器返回真实 id 后再回填，
  这样「刚建的卡片」和「服务器上的卡片」在队列里能对上。
- 读取是「缓存 → 网络」两段式：先 yield 缓存让界面秒开（离线也有内容），
  再 yield 服务端结果。
- 有一个坑：flush 之前要确认每个 op 该走哪条路由。`legacy` 标记就是为列排序那个老路由加的，
  不然会拿新前缀去打老接口，一律 405。

## 五、桌面端的一些细节

**窗口**用 `window_manager`：普通窗口（Dock + Cmd+Tab + 可缩放），不是悬浮弹窗；
尺寸和位置持久化。注意 `getBounds()` 在窗口最小化时可能返回 `-32000` 这类哨兵值，
恢复前要校验。

**主题**是双套配色 + 三档（跟随系统 / 亮色 / 暗色）。踩的一次坑是：
配色原来写成 `static const` 的全局常量，改成支持亮暗后，`const` 全炸了（一百多处编译错误）。
教训是**颜色一开始就别写成 const**，写成 `static Color get` 从当前模式算。

**横向滚动的列**：Flutter 的横向 `ListView` 只吃 `dx`，普通鼠标滚轮（`dy`）
不会让它滚，所以得自己在 `Listener.onPointerSignal` 里把 `dy` 转成横向滚动。
但第一版转得太粗暴，指针落在列里的卡片列表上时，**卡片在纵滚、整列也在横滑**，
两个方向一起动。最后按「指针落在哪」分流：列内归列，列外才横滚。

**Keychain**：`flutter_secure_storage` 在本地 ad-hoc 签名
（`CODE_SIGN_IDENTITY = "-"`）下写入会报 `-34018`。加 `keychain-access-groups`
会让本地构建失败，所以最终选择是「写入失败 → 回退到本地文件 + 在设置页明确告诉用户
现在是明文存储」。

## 六、值得吗

值得。现在它是我在 Mac 上打开最多的窗口之一：全屏放看板，拖卡片改状态，
断网在高铁上也能记东西，回到工位自动补发。

代码在 GitHub 上（AGPL-3.0），Release 里有打包好的 app：

- 仓库：`https://github.com/<you>/nextcloud-deck-desktop`
- 接口笔记（上面这些坑的完整版）：`docs/deck-api-notes.md`

如果你也在 Nextcloud 上管着几百张卡片，欢迎试试，也欢迎直接把坑补进那份笔记里。
