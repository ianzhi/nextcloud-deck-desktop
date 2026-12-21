# F-Droid / IzzyOnDroid

F-Droid 自己在构建机上从源码重编、用自己的 key 签名，所以这里只放「怎么编」的元数据和
「怎么描述这个应用」的素材。

## 仓库里已经有的

- `fastlane/metadata/android/{en-US,zh-CN}/`：标题、短描述（<80 字）、完整描述、
  512×512 图标、`changelogs/<versionCode>.txt`。上游改了这些，F-Droid 会自动跟着更新。
- `tools/fdroid/com.ianzhi.flutter_nc_deck.yml`：fdroiddata 的构建元数据草稿。

## 还差的

- `fastlane/metadata/android/<locale>/images/phoneScreenshots/1..5.png`：真机截图
  （看板、卡片详情、深色模式、我的、设置），F-Droid 商店页没有截图基本不会收。
- 每个发版 commit 打 tag（`v0.1.1` 这样），`UpdateCheckMode: Tags` 靠它找新版。

## 提交流程

1. fork `fdroid/fdroiddata`，把 `com.ianzhi.flutter_nc_deck.yml` 放进 `metadata/`；
2. `fdroid readmeta` / `fdroid lint` / `fdroid build com.ianzhi.flutter_nc_deck` 跑通；
3. 提 MR，标签用 `New App`，等打包者 review；
4. 首次收录通常几周起步，中途可能被要求改构建脚本，按评论改就行。

## 为什么能过二进制扫描

- APK 里不带任何预编译 `.so`：Android 用系统 SQLite（`sqflite`），桌面走
  `sqflite_common_ffi`，`jniLibs/libsqlite3.so` 已经删了；
- Flutter 引擎和 Dart 包由 `srclibs: flutter@stable` + `pub get` 现场从源码/缓存取，
  缓存目录在 `scandelete` 里；
- 没有 Firebase、Play 服务这类专有依赖。

## 更快的路

先上 IzzyOnDroid（同样从源码构建，几天内就能上，可以直接抓 GitHub Release），
跑顺了再把同一份 yml 拿去敲官方 F-Droid。
