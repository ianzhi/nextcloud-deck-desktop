# 仓库开通清单（在 GitHub 网页上点几下）

代码侧的东西已经在仓库里了：`LICENSE`、README、CI、Release 流水线、issue 模板。
下面这些只能在网页上设置，照着填一遍就行。

## 1. 建仓库（已完成）

- 名字：`nextcloud-deck-desktop`
- 描述（About 那一栏，用英文，更容易被搜到）：

```
Unofficial cross-platform client for Nextcloud Deck: offline-first kanban with drag & drop, attachments, comments, activity, browser login without app passwords. macOS now; Windows, Linux, Android, iOS next.
```

- 主页（Website）：指向博客那个产品页，例如 `https://your.site/deck-desktop`

## 2. About 里的 Topics

复制粘贴这一串（GitHub 的 topics 用空格分隔）：

```
nextcloud nextcloud-deck deck kanban flutter macos desktop-client self-hosted
```

## 3. 首次推送

```bash
git remote add origin git@github.com:ianzhi/nextcloud-deck-desktop.git
git push -u origin main
```

推完会立刻跑一次 CI（`.github/workflows/ci.yml`）：macOS runner 上 `flutter analyze` +
58 条测试。

## 4. 发第一个版本

```bash
# 二选一
git tag v0.1.0 && git push origin v0.1.0     # 直接打标签
# 或者：把 pubspec.yaml 的 version 改成 0.1.1 再提交推送
```

`.github/workflows/release.yml` 会构建 Release、用 `tools/make-dmg.sh` 打 dmg、出 sha256，
并创建 GitHub Release（`Deck-Desktop-0.1.0-macos.dmg`，盘内含应用、Applications 快捷方式、
一份「打开前先读我」）。

## 5. 顺手的几项设置

- **Releases → 勾选 "Set as the latest release"**：首次发的那个版本记得是最新的，
  产品页脚本读的就是 `releases/latest`。
- **Issues**：模板已经在 `.github/ISSUE_TEMPLATE/`，不用额外配置。
- **Security → Private vulnerability reporting**：打开，允许私下报安全问题。
- **Branches → 保护 main**：至少勾上 "Require status checks"，把 `test` 选上，
  这样 CI 挂了不能直接合。
- **Discussions**：想接社区讨论就开，不想接就不开（issue 已经够用）。
- **Social preview**：传一张截图（看板界面），仓库链接被分享时好看很多。

## 6. 首版 Release 的文案

Release 的正文由流水线自动写（含安装说明与校验命令），不用手写。
如果需要补一句「这是首个公开版本」，直接在网页上编辑那个 Release 追加即可。
