# 更新记录

格式按 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号按语义化版本。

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

[0.2.1]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.1
[0.2.0]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.2.0
[0.1.0]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.1.0
