# Deck 服务端能力补齐：实施清单

本文件是「API 覆盖缺口」的实施计划，按阶段拆成可独立提交的任务。每项都写清接口、参数、改动位置与验收标准。

- 仓库：`/Users/ianzhi/Code/flutter-nc-deck`（Flutter，AGPL-3.0，i18n 中英双语）
- API 层：`lib/src/core/deck_client.dart`（已封装 `_api` / `_ocs` / `_apiV11` / `_legacy` 四种路径前缀）
- 模型：`lib/src/core/models.dart`
- 状态与动作：`lib/src/providers/providers.dart`
- 界面：`lib/src/ui/`（`board_view.dart` 看板、`card_detail.dart` 卡片详情、`settings_view.dart`、`board_trash_view.dart`）
- 文案：`lib/src/i18n/deck_strings.dart`（抽象 getter）+ `strings_zh.dart` + `strings_en.dart`，两份实现都要补，否则编译不过
- 测试：`test/`，可参照 `assignee_test.dart`、`attachment_v11_test.dart`、`comments_activity_test.dart`、`board_trash_test.dart`
- 目标：只补 API 层 + 最小必要 UI，不改整体视觉与交互风格（视觉规范见 [DESIGN.md](DESIGN.md)）

## 1. 必须遵守的约定

1. 每个请求都带 `OCS-APIRequest: true`（已在 Dio 默认头里）。
2. 路径有四组，别混：
   - `/index.php/apps/deck/api/v1.0/...`
   - `/index.php/apps/deck/api/v1.1/...`（附件读写）
   - `/index.php/apps/deck/...`（列排序等老路由，无 `api` 段）
   - `/ocs/v2.php/apps/deck/api/v1.0/...`（评论、config、session）
3. 卡片/列的 `PUT` 是全量覆盖，必须把当前字段一起发出去。
4. 卡片 `PUT` 必须回传 `lastModified`，不匹配返回 409（已映射为 `DeckConflictException`）。
5. 新写的 JSON 请求统一走 `_get/_post/_put/_delete`，才能复用 `_guard` 的离线队列；multipart 上传不要进队列。
6. Dio 全局 `validateStatus` 只放行 <400，要处理 304 的接口需单独放开（参照 `fetchNotifications`）。
7. 新增模型字段一律容错（`num` / `String` 都认，缺字段给默认值），服务端各版本差异很大。

## 2. 阶段一（P0）：看板成员与权限

### 2.1 扩 `DeckBoard` 模型

`GET /boards/{id}` 返回的以下字段目前都没解析，ACL 功能依赖它们：

```json
{
  "owner": {"uid": "admin", "displayname": "Administrator"},
  "permissions": {"PERMISSION_READ": true, "PERMISSION_EDIT": true,
                  "PERMISSION_MANAGE": true, "PERMISSION_SHARE": true},
  "acl": [{"id": 1, "type": 0, "boardId": 1, "permissionEdit": true, "permissionShare": false,
           "permissionManage": false, "owner": false,
           "participant": {"uid": "bob", "displayname": "Bob"}}],
  "users": [{"uid": "bob", "displayname": "Bob"}],
  "settings": {"notify-due": "off", "calendar": true}
}
```

新增字段：`ownerUid`、`permissions`（四个 bool）、`acl`（`List<DeckAcl>`）、`members`、`settings`。
新增模型 `DeckAcl{id, type, participantUid, displayName, permissionEdit, permissionShare, permissionManage, isOwner}`。

### 2.2 新增客户端方法

| 方法 | 接口 |
| --- | --- |
| `searchSharees(String term)` | `GET /ocs/v2.php/apps/files_sharing/api/v1/sharees?format=json&itemType=file&shareType=0&search=term`，返回 users/groups/circles 三类候选 |
| `addBoardAcl(...)` | `POST /boards/{boardId}/acl` |
| `updateBoardAcl(...)` | `PUT /boards/{boardId}/acl/{aclId}` |
| `deleteBoardAcl(...)` | `DELETE /boards/{boardId}/acl/{aclId}` |

请求体：

```json
// POST
{"type": 0, "participant": "bob", "permissionEdit": true, "permissionShare": false, "permissionManage": false}
// PUT
{"permissionEdit": true, "permissionShare": false, "permissionManage": false}
```

`type`：`0` 用户、`1` 组、`7` Circle。响应是 ACL 数组，直接整体替换本地 `board.acl`。

### 2.3 UI

- 入口放在看板设置（现有 `updateBoard` 的那个弹窗/页），新增「成员与权限」区。
- 列表每行：头像 + 显示名 + 三个开关（可编辑 / 可再分享 / 可管理）+ 移除。
- 顶部「添加成员」：输入框调 `searchSharees`，下拉选人后选类型再加。
- 按 `board.permissions.PERMISSION_MANAGE` 控制整个入口的可见性，没有管理权就隐藏；`PERMISSION_SHARE` 控制「可再分享」开关是否可编辑。

### 2.4 验收

- 能给用户/组加权限、改权限、移除；刷新后状态一致。
- 无管理权的账号看不到入口。
- 被移除的成员重新进板时 403，客户端给出可读提示。

## 3. 阶段二（P0）：标签 CRUD

### 3.1 客户端方法

| 方法 | 接口 | 请求体 |
| --- | --- | --- |
| `createLabel(boardId, title, color)` | `POST /boards/{id}/labels` | `{"title":"Bug","color":"FF7A66"}` |
| `updateLabel(boardId, labelId, title, color)` | `PUT /boards/{id}/labels/{labelId}` | 同上 |
| `deleteLabel(boardId, labelId)` | `DELETE /boards/{id}/labels/{labelId}` | — |

- `color` 是 6 位十六进制、不带 `#`。
- 删除标签会从所有卡片上移除，成功后要同步清理本地缓存的 `card.labels`。
- 名字超长会 400，错误信息里有说明，直接用 `DeckException.message` 展示。

### 3.2 UI

- 看板设置里加「标签」区：色块 + 名称 + 编辑 + 删除 + 新建。
- 卡片详情里现有的标签勾选列表复用，不用改。

### 3.3 验收

- 新建/改名/换色/删除后，卡片上的标签条（`LabelDots`）与筛选栏同步更新。
- 删除标签后，原卡片不再显示该标签且不报错。

## 4. 阶段三（P1）：评论能力补全 ✅ 已完成

> 已落地（v0.4.9 前）：`fetchComments(offset)` + `updateComment`；评论页滚到底自动翻页（每页 50 条，另有「加载更早的评论」兜底按钮）；自己的评论才有编辑入口，多行弹窗改完就地替换；文案上限 1000 字前后端都拦。合并/分组/编辑权限抽到 `lib/src/core/comment_threads.dart` 便于单测（`comments_paging_test.dart`、`comment_update_test.dart`）。

1. 分页：`fetchComments` 增加 `offset` 参数，按 50 条一页；卡片详情滚到底加载下一页。
2. 编辑：新增 `updateComment(cardId, commentId, message)` → `PUT /cards/{cardId}/comments/{commentId}`，body `{"message": "..."}`。服务端只允许作者改，非作者 403，UI 只在 `actorId == 当前 uid` 时显示编辑。
3. 文案上限 1000 字符，前端做长度校验。

验收：一张 120 条评论的卡能翻到底；编辑后刷新一致；别人的评论没有编辑入口。

## 5. 阶段四（P1）：板级设置 ✅ 已完成

`POST /ocs/v2.php/apps/deck/api/v1.0/config/{boardId}/{key}`，body `{"value": ...}`。

| key | 取值 |
| --- | --- |
| `notify-due` | `"off"` / `"assigned"` / `"all"` |
| `calendar` | `true` / `false` |
| `cardIdBadge` | `true` / `false` |
| `cardDetailsInModal` | `true` / `false` |

> **已落地**：`fetchBoardConfig`（`GET /config/{boardId}`）+ `setBoardConfig`（`POST /config/{boardId}/{key}`，body `{"value": ...}`）；板设置里新增「提醒与日历」分区（到期提醒三档、日历开关），值以 config 回读为准、读不到退回板详情；只有管理权限才显示。测试见 `test/board_settings_test.dart`。
>
> 文档里对「板级设置要不要加 `board:{id}:` 前缀」自相矛盾，先用 `POST /config/{boardId}/{key}` 实测，不行再换 `POST /config/board:{boardId}:{key}`。结论要补进代码注释。

UI：看板设置里加两项——到期提醒策略（三选一）、是否同步到日历（开关，文案说明「开启后卡片会作为任务出现在你的日历里」）。

## 6. 阶段五（P2）：归档列与附件恢复 ✅ 已完成

> **已落地**：`fetchArchivedStacks`（`GET /boards/{id}/stacks/archived`）+ 看板底部「已归档列」折叠条（列出列名与卡片数，一键恢复）；`fetchAttachments` 不再过滤 `isDeleted`，附件区加了「显示已删除」开关，软删项标灰并给「恢复」（先试 v1.1，404/405 回落 v1.0）。测试见 `test/attachment_restore_test.dart`。
>
> 1. 归档列：新增 `fetchArchivedStacks(boardId)` → `GET /boards/{id}/stacks/archived`；看板底部加「已归档列」折叠区，列出归档列及卡片数，点「恢复」调已有的 `updateStack(archived: false)`。
2. 附件恢复：`fetchAttachments` 不再过滤 `isDeleted`，改由调用方决定是否展示；新增 `restoreAttachment(...)` → `PUT /boards/{b}/stacks/{s}/cards/{c}/attachments/{id}/restore`（文档在 v1.0 组，实测 v1.1 是否支持，不支持就回落 v1.0）；卡片附件区加「显示已删除」开关，已删除项显示恢复/彻底删除。

## 7. 阶段六（P2）：性能与信息补齐 ✅ 已完成

> **已落地**：`fetchBoards({details})` 一次带回列与卡片（`syncNow` 用它）；`DeckCard` 有了 `commentsUnread` / `overdue`，看板里未读卡片数字转 accent，「我的」顶部新增「未读评论」入口与聚合页；`deleteNotification(id)` 接上通知划删；`fetchBoards` / `fetchBoard` 走 ETag 条件请求，304 抛 `DeckNotModified`，上层继续用本地缓存，ETag 台账存在本地库 `meta` 表（按账号分库）。测试见 `test/board_details_test.dart`、`test/etag_cache_test.dart`。
>
> 取舍：附件列表没有本地缓存，命中 304 也没东西可复用，所以没给它加条件请求；单列 / 单卡接口当前没有调用点，等有页面用的时候再按同样方式接。

1. `details=true`：`fetchBoards` 增加参数 `GET /boards?details=true`，一次带回 `labels/stacks/users/acl`，首屏刷新用；默认仍走轻量版。
2. ETag / 条件请求：板列表、单板、列列表、单列、单卡、附件列表都返回 `ETag`；带 `If-None-Match` 命中返回 304；`/boards`、`/boards/{id}/stacks` 还支持 `If-Modified-Since`。本地按「板 id / 列 id」缓存 etag，刷新时带上，304 直接复用本地数据。注意子元素变更会把父级 ETag 一起改掉，304 只代表「真没变」，200 回来仍需 diff。实现时把 304 单独放行，参照 `fetchNotifications`。
3. 未读评论：解析卡片字段 `commentsUnread`、`overdue` 进 `DeckCard`；卡片角标显示未读数，「我的」页做「有未读评论的卡」聚合。
4. 通知关闭：新增 `deleteNotification(id)` → `DELETE /ocs/v2.php/apps/notifications/api/v2/notifications/{id}`；通知页「清除」调用它，本地已读状态继续保留（无批量接口，只能逐条）。

## 8. 阶段七（P3，可延后）：会话与导入 ✅ 已完成（导入只做客户端层）

> **已落地**：会话三件套在 `lib/src/core/board_session.dart`——打开看板 `PUT /ocs/.../session/create` 登记，每 4 分钟 `POST /session/sync` 续期（404 视为 token 过期，自动重登记），切板/退出时 `POST /session/close`；失败一律静默，断网也不进离线队列（会话短命，补发没意义）。客户端另有 `fetchImportSystems` / `fetchImportConfig` / `importBoard` 与 `updateAttachment`（v1.1 的 `PUT .../attachments/{id}`）。测试见 `test/board_session_test.dart`。
>
> **导入没做界面**：`getSystems` / `config/system/{schema}` / `POST /boards/import` 上游仍标 v1.2 unreleased，1.19 线上服务器大概率 404；而且 Trello 侧 `config`/`data` 的真实结构没有服务器可验证，硬做一个界面等于把没验过的 JSON 形状塞给用户。现在客户端已就绪，等有能连的 Deck ≥ 1.2（或 1.19 之后放开）再补入口，届时先 `fetchImportSystems` 探测、空列表就隐藏。
>
> **附件更新**：客户端方法已加，卡片附件区暂时没有「改标题」入口——需求还不明确，先不铺 UI。

- 会话：`PUT /session/create`、`POST /session/sync`（定期续期）、`POST /session/close`。只能登记「自己在这个板」，产品功能有限（在线人数需服务端配合），建议先只登记 issue。
- 导入：`GET /boards/import/getSystems`、`GET /boards/import/config/system/{schema}`、`POST /boards/import`。API 标注 v1.2 unreleased：用 `capabilities.deck.version` 判断，探测失败就隐藏入口。实现前先确认 Trello 侧 data 结构。
- 附件原地更新：`PUT .../attachments/{id}` 仅支持 `deck_file`，低优先级。

## 9. 工程清理（顺手做）✅ 已完成

`lib/src/providers/providers.dart` 里 `moveStack`、`renameStack` 是自己拼的原始请求，与 `deck_client.reorderStack` / `updateStack` 重复；`reorderStack` / `updateStack` 目前零调用。统一改为调用客户端方法（注意 `reorderStack` 走 legacy 前缀、`order` 从 0 开始），再补一条测试。

> **落地说明**：在线路径没法直接换成客户端方法——离线写队列要求 `PendingOp` 自带 method/path/body，重放时走的就是这套线格式。所以改成「线格式只有一处定义 + 测试锁住」：`test/stack_reorder_test.dart` 用真实 HTTP 服务器断言列排序打到 `PUT /index.php/apps/deck/stacks/{id}/reorder`（`order` 从 0 起）、列改名打到 `PUT .../api/v1.0/boards/{id}/stacks/{sid}` 且带全量字段；`deck_client` 里的同名方法与之对齐，改任一边都会红。

## 10. 实施顺序与提交拆分

1. 模型扩展（2.1）→ 单元测试
2. 标签 CRUD（3）+ UI
3. ACL + sharees 搜索（2）+ UI
4. 评论分页与编辑（4）
5. 板设置（5）
6. 归档列 + 附件恢复（6）
7. `details=true` / ETag / `commentsUnread` / 通知删除（7）
8. 工程清理（9）

每次提交带对应 i18n 文案，`flutter analyze` + `flutter test` 必须干净。

## 11. 测试清单

- `test/acl_test.dart`：路径 `/boards/{id}/acl`、body 三档权限、type 0/1/7、403 映射
- `test/labels_test.dart`：color 去 `#`、删除后卡片标签清理
- `test/comments_paging_test.dart`：offset 传参正确、翻页去重
- `test/comment_update_test.dart`：非作者不展示入口
- `test/board_settings_test.dart`：notify-due 三态、config 路径实测结论写进注释
- `test/attachment_restore_test.dart`：v1.0/v1.1 回落逻辑
- `test/etag_cache_test.dart`：304 复用缓存、200 走 diff

## 12. 明确不做

- 卡片父子/依赖关系（服务端无此模型）
- 实时推送（等上游接 `notify_push`，现在只能轮询）
- 跨板全文搜索（客户端本地索引另立任务）
- 板级 Webhook（服务端无接口）
