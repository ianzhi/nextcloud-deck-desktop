# 更新记录

格式按 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，版本号按语义化版本。

## [未发布]

### 变更

- 本地缓存与离线队列从一堆 JSON 文件换成单账号一个 SQLite 库（`cache.db`）：
  缓存和队列一个事务写完，卡片按行摊平并带到期日索引，为后续搜索 / 到期视图打底
- 升级时自动把旧的 `boards.json` / `board-N.json` / `comments-N.json` / `queue.json`
  导入新库，成功导入的文件改名为 `.bak` 保留
- 应用密码改为随配置保存，不再走系统钥匙串（自签构建每次启动都要授权）

### 新增

- Android 支持：`android/` 平台工程、清单权限、自适应图标，窄屏下左侧看板列表收进抽屉
- 窄屏底部标签栏：一级入口「看板」「我的（账号与设置）」，切标签时看板不被重建
- 设置页在移动端隐藏「检查更新」（更新只针对桌面安装包）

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

[0.1.0]: https://github.com/ianzhi/nextcloud-deck-desktop/releases/tag/v0.1.0
