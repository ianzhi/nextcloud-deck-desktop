# 提审 fdroiddata（F-Droid 主仓库）

本目录的 `com.ianzhi.flutter_nc_deck.yml` 就是最终要放进 fdroiddata 元数据目录的文件，
不含注释，可直接复制。提审前先确认下面几条，缺一条都会被 CI 打回。

## 提审前检查

1. **仓库公开可匿名 clone**：`https://github.com/ianzhi/nextcloud-deck-desktop`
2. **tag 已推送**：元数据里 `commit: v0.4.7` 要能在远端解析（`git push origin main --tags`）
3. **`pubspec.lock` 已入库**：构建走 `flutter pub get --enforce-lockfile`
4. **版本号来源**：`pubspec.yaml` 的 `version: 0.4.7+24` → versionName 0.4.7 / versionCode 24，
   与元数据里的 `Builds` 和 `CurrentVersion(-Code)` 一致
5. **fastlane 素材齐全**：`fastlane/metadata/android/{en-US,zh-CN}/` 下的描述、图标、
   截图与 `changelogs/24.txt`；截图由 `bash tools/screenshots/install.sh` 从界面代码
   生成（zh/en 各 5 张，1170×2532，用的是 mock 数据的演示看板，不含真实账号内容），
   不需要真机或模拟器
6. **签名指纹**：`AllowedAPKSigningKeys` 是我们的 release key
   （`keytool -printcert -jarfile app-release.apk` 得 `5D50:A7:1A:…:AF`，元数据里写成小写无冒号）

## 本地复现构建（跟 F-Droid 一样从干净源码树开始）

```bash
rm -rf /tmp/fdcheck && mkdir -p /tmp/fdcheck
git archive HEAD | tar -x -C /tmp/fdcheck
cd /tmp/fdcheck && rm -rf linux macos windows
export PUB_CACHE=$(pwd)/.pub-cache
~/flutter/bin/flutter config --no-analytics
~/flutter/bin/flutter pub get --enforce-lockfile
~/flutter/bin/flutter build apk --release
ls -l build/app/outputs/flutter-apk/app-release.apk
```

没有 `android/key.properties` 时 gradle 会退回 debug 签名，这是**预期行为**：
F-Droid 拿到 APK 后会用自己的仓库密钥重签，仓库里不放任何私钥。

## 提交流程

```bash
# 1. fork https://gitlab.com/fdroid/fdroiddata（GitLab 账号，首次 clone 可 --depth 1）
git clone --depth 1 https://gitlab.com/<你的账号>/fdroiddata.git
cd fdroiddata

# 2. 放元数据
cp <本项目>/tools/fdroid/com.ianzhi.flutter_nc_deck.yml metadata/

# 3. 本地校验（推荐用 buildserver 镜像，本机装 fdroidserver 也行）
docker run --rm -v $(pwd):/repo -w /repo \
  registry.gitlab.com/fdroid/fdroidserver:buildserver \
  bash -c "apt-get update -qq && fdroid lint com.ianzhi.flutter_nc_deck"

# 4. 提交 MR
git checkout -b deck-desktop
git add metadata/com.ianzhi.flutter_nc_deck.yml
git commit -m "New App: Deck Desktop (com.ianzhi.flutter_nc_deck)"
git push origin deck-desktop
```

MR 标题：`New app: Deck Desktop (com.ianzhi.flutter_nc_deck)`，标签选 **New App**。

## MR 描述（可直接粘贴）

```
Unofficial Nextcloud Deck client (Flutter). Requires the user's own Nextcloud instance
with the Deck app enabled; no accounts, no analytics.

- Build: flutter 3.22.1 srclib, `flutter pub get --enforce-lockfile` then
  `flutter build apk --release`. Desktop platform dirs are removed before build.
- The repo does not ship any signing key; gradle falls back to debug signing and
  F-Droid re-signs the APK as usual.
- AllowedAPKSigningKeys is the upstream release key used for the GitHub APK builds,
  so users can move between the two without uninstalling.
- No Google Play Services / Firebase / ads / crash reporters. SQLite is the system
  library (no bundled libsqlite3.so).
- Changelog for this version: fastlane/metadata/android/en-US/changelogs/24.txt
```

## 审核大概率会问的三件事

| 问题 | 答复 |
| --- | --- |
| `android:usesCleartextTraffic="true"` | 自建 Nextcloud 常跑在内网 http 上（家庭 NAS、局域网），客户端要和网页版一样能连；不连任何第三方服务 |
| 赞赏收款码 | 纯本地图片，只显示二维码与「纯自愿、不解锁功能」的说明，没有任何购买或付费解锁逻辑 |
| 应用依赖外部服务 | 只连用户自己填的 Nextcloud 实例，不是某家厂商的云；无 `NonFreeNet` |

## 构建环境的两处让步（MR !64001）

| 项目 | 现状 | 原因 |
| --- | --- | --- |
| `sudo` 装 JDK 17 | 从 Adoptium 下载固定版本 Temurin 17.0.21.1+2 的 tarball（带 sha256 校验）解到 `/opt/jdk17`，构建步骤 export `JAVA_HOME=/opt/jdk17` 并把其 bin 放到 PATH 最前 | Flutter 3.22 带的是 Gradle 7.6.3 + AGP 7.3，跑不了 F-Droid 构建机的默认 JDK 21（`Unsupported class file major version 65`）；Debian trixie 已不再提供 `openjdk-17-jdk-headless` 包 |
| `UpdateCheckMode: None` | 版本升级目前手动提 MR | Flutter 在构建时才把 `versionName/versionCode` 从 pubspec 注入，`AndroidManifest.xml` 里没有版本号，`fdroid checkupdates` 读不到。下个版本在 manifest 里写死版本号后可改回 `Tags` |
| 可复现构建 | 暂未开启 | Flutter 工具链尚未做到可复现；APK 由 F-Droid 重新签名，同时 `AllowedAPKSigningKeys` 留了上游发布签名 |

## 后续每一版

1. 升 `pubspec.yaml` 的 version（`0.4.8+25`），打注解 tag 并 push
2. 新增 `fastlane/metadata/android/{en-US,zh-CN}/changelogs/25.txt`
3. 给 fdroiddata 提一个 MR，`Builds` 里加一条 0.4.8 / 25（`AutoUpdateMode: Version` +
   `UpdateCheckMode: Tags` 生效后，维护者也可以自动跟上）

## 截图

```bash
bash tools/screenshots/install.sh   # 渲染 → tools/screenshots/out/ → 拷进 fastlane
```

`tools/screenshots/export_screens_test.dart` 用假数据把真实的看板 / 我的一天 / 通知 /
到期 / 我的页面按 1170×2532 渲染成 PNG：不连服务器、不含任何真实账号内容，改界面后
重跑一次就能跟上，提交的截图与 `out/` 逐字节一致。

## 待办

- 上传前跑一次 `fdroid lint`，确认没有「No changelog for version」这类告警

