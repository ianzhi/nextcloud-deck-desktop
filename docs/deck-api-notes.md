# Deck REST API 笔记（对着 Nextcloud 35 + Deck 1.19.3 实测）

这份笔记是开发 [Deck Desktop](../README.md) 时一条条试出来的。官方文档比较粗，
很多行为只能看服务端控制器源码（`nextcloud/deck` 的 `lib/Controller/*ApiController.php`
与 `appinfo/routes.php`）+ 真实环境验证。

约定：`{base}` = `https://your.cloud`，普通 REST 前缀是
`{base}/index.php/apps/deck/api/v1.0`。

## 0. 通用的两个头

```
OCS-APIRequest: true
Accept: application/json
Authorization: Basic base64(user:appPassword)
```

`OCS-APIRequest` 不带会直接 401，很容易被误判成「密码错了」。
应用密码用 Login Flow v2 让服务器生成，不要让用户自己去建。

## 1. 认证：Login Flow v2

1. `POST {base}/index.php/login/v2` → `{login, poll: {token, endpoint}}`
2. 浏览器打开 `login`，用户登录并授权
3. 轮询 `POST poll.endpoint`，body `{token}`：
   - **404 = 还没授权**（不是错误，继续等）
   - 200 → `{server, loginName, appPassword}`

授权页上显示给用户看的应用名，来自请求的 `User-Agent`；登录后生成的那条
应用密码在「设置 → 安全 → 设备与会话」里的名字也是 UA。所以别用 HTTP 客户端默认 UA。

## 2. 看板 / 列 / 卡片：三个接口才拼出一块看板

| 用途 | 请求 |
| --- | --- |
| 看板列表 | `GET /boards` |
| 看板元数据 | `GET /boards/{boardId}`（title / color / labels / permissions / archived） |
| 列（含卡片） | `GET /boards/{boardId}/stacks`（每列带 `cards`） |
| 单卡 | `GET /boards/{boardId}/stacks/{stackId}/cards/{cardId}` |

**最容易踩的坑**：只调 `GET /boards/{id}` 会得到一块「有标题、没有列」的空看板。
必须把 `/stacks` 的结果按 stack id 合进去。客户端里是 `DeckClient.fetchBoard()`
并行拉这两个接口再合并。

## 3. 移动卡片：目标列只能写在路径里

```
PUT /boards/{boardId}/stacks/{目标列}/cards/{cardId}/reorder
body: {"order": 0, "stackId": 目标列}
```

- 控制器签名是 `reorder(int $cardId, int $stackId, int $order)`，`$stackId` 来自
  **路由参数**。Nextcloud AppFramework 会用 URL 上的值覆盖 body 里的同名参数，
  所以 body 里的 `stackId` 完全无效。
- 后果特别阴险：**请求返回 200，卡片却没动**（只有 `order` 变了）。客户端这边
  看到的「拖过去又跳回来」就是它 —— 本地乐观更新完之后一刷新被服务端覆盖。
- `order` 是 **0 起**的列内序号。同列插入时，最好把整列重排成 `0..n-1`，
  否则两个卡片撞同序号，排序结果不稳定。

## 4. 列排序：走不带 api 前缀的老路由

```
PUT {base}/index.php/apps/deck/stacks/{stackId}/reorder
body: {"order": 0}
```

- 带 `api/v1.0` 前缀的同类地址会返回 **405**。
- 同样是 0 起序号。

## 5. 卡片更新：必填 `owner`，且不认 `labels`

`CardApiController::update(string $title, $type, string $owner, string $description = '', ...)`
—— `owner` **没有默认值**，缺了就是 400（body 里其它字段写得再全也没用）。
`owner` 取卡片 JSON 里的 `owner.uid`。

另外：

- 它是**全量覆盖**，每次要把当前 title / description / order / duedate / archived / color 一起发。
- `labels` 传了也会被忽略。标签必须单独调：
  - `PUT /boards/{b}/stacks/{s}/cards/{c}/assignLabel` body `{"labelId": id}`
  - `PUT /boards/{b}/stacks/{s}/cards/{c}/removeLabel` body `{"labelId": id}`
- 颜色是 6 位十六进制、不带 `#`。
- 到期日字段是 `duedate`（ISO8601），清空写 `null`。

## 6. 评论 / 活动 / 附件在不同的命名空间

| 内容 | 位置 |
| --- | --- |
| 评论列表 / 新增 | OCS：`/ocs/v2.php/apps/deck/api/v1.0/cards/{cardId}/comments` |
| 活动流 | activity 应用：`/ocs/v2.php/apps/activity/api/v2/activity/deck?object_type=deck&object_id={cardId}` |
| 附件列表 | OCS：`/ocs/v2.php/apps/deck/api/v1.0/cards/{cardId}/attachments` |
| 附件删除 | REST：`DELETE /boards/{b}/stacks/{s}/cards/{c}/attachments/{id}` |

## 7. 405 而不是 404

Deck 的路由组是按 `path + verb` 精确匹配的。路径对、方法不对，或者路径少一段，
常见返回是 **405**；真正「没这个路由」才会 404。
所以客户端里不能用 404 判断「这个功能服务端不支持」。

## 8. 软删除

附件删除后，列表接口仍会返回它，只是带 `deletedAt`。渲染时要过滤掉，
否则用户会看到「删了还在」。

## 9. 本地优先的写法（客户端侧的经验）

- 写操作统一建模成 `PendingOp {method, path, body, legacy, localId}` 入队，
  先改本地缓存、立刻出界面，再尝试 flush。
- 离线新建的实体用**负的临时 id** 占位，服务端返回真实 id 后回填。
- 联网时的读取顺序是「缓存 → 网络」：先 yield 缓存让界面秒开，再 yield 服务端结果。
- `flush()` 之前先确认队列里的 `legacy` 标记，否则会把老路由的请求打到新前缀上。

## 10. 值得一提的平台细节

- **Keychain + ad-hoc 签名**：`CODE_SIGN_IDENTITY = "-"` 且没有 `keychain-access-groups`
  时，`flutter_secure_storage` 写入会报 `-34018`。给工程加 `keychain-access-groups`
  会让本地构建失败，所以客户端做了「写入失败 → 明文文件 + 界面明确提示」的回退。
- **窗口位置持久化**：`window_manager` 的 `getBounds()` 在恢复最小化状态时会返回
  `-32000` 之类的哨兵值，恢复前要校验。
- **横向滚动的列**：Flutter 的横向 `ListView` 只吃 `dx`，普通鼠标滚轮（`dy`）
  不会让它滚动，需要自己在 `Listener.onPointerSignal` 里转，但要**排除指针落在
  列内**的情况，否则卡片纵向滚动会和列横向滚动同时发生。
