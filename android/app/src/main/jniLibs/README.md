# 随包的 libsqlite3

Android 系统里只有给系统自己用的 `libsqlite.so`，没有 Dart `sqlite3` 包要加载的
`libsqlite3.so`，所以这里按 ABI 各放一份，打包进 APK 的 `lib/<abi>/`。

- 来源：`sqlite3_flutter_libs` 0.5.28 的 Android 产物（SQLite 3.45.x，public domain，
  见 https://www.sqlite.org/copyright.html）
- 用途：`lib/src/core/local_store.dart` 通过 `package:sqlite3` 打开本地缓存库
- macOS / Linux：不读这里，直接用系统自带的 libsqlite3

## 为什么要自己放，而不是加 sqlite3_flutter_libs

它的 macOS pod 依赖 CocoaPods CDN 上的 `sqlite3` pod，而 `cdn.cocoapods.org` 会
301 到 `cdn.jsdelivr.net`，国内网络经常取不到；桌面端本来就有系统库，不需要它。
自己放三个 `.so` 换来的是：`pod install` 只用现有依赖、不需要 NDK/CMake、
macOS 构建链完全不受影响。

## 怎么刷新

需要跟进 SQLite 版本时：

```bash
# 1. 临时加回依赖并构建
flutter pub add sqlite3_flutter_libs:0.5.28
flutter build apk --release

# 2. 从 APK 里导出三个 ABI 的库
unzip -j build/app/outputs/flutter-apk/app-release.apk 'lib/*/libsqlite3.so' -d /tmp/sqlite
# 按 ABI 分别覆盖到本目录的 arm64-v8a / armeabi-v7a / x86_64

# 3. 去掉依赖，确认 macOS 构建不受影响
flutter pub remove sqlite3_flutter_libs
flutter build macos --release
```

更新后记得在 CHANGELOG 里记一条，并核对 APK 里 `lib/<abi>/libsqlite3.so` 仍然存在。
