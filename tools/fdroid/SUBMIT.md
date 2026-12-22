# fdroiddata 提审材料

本目录是提给 [fdroiddata](https://gitlab.com/fdroid/fdroiddata) 的元数据草稿。
正式提交流程（需要 GitLab 账号，`fdroidserver` 在本地或容器里跑）：

```bash
# 1. fork + 克隆（首次体积较大，可以 --depth 1）
git clone --depth 1 https://gitlab.com/<你的账号>/fdroiddata.git
cd fdroiddata

# 2. 放进元数据
cp <本项目>/tools/fdroid/com.ianzhi.flutter_nc_deck.yml metadata/

# 3. 本地校验与试构建（需要 fdroidserver；Docker 镜像 registry.gitlab.com/fdroid/fdroidserver:buildserver）
fdroid lint com.ianzhi.flutter_nc_deck
fdroid build -v -l com.ianzhi.flutter_nc_deck:4

# 4. 提交 MR，标题 "New App: Deck Desktop (com.ianzhi.flutter_nc_deck)"，关联 issue
git checkout -b deck-desktop
git add metadata/com.ianzhi.flutter_nc_deck.yml
git commit -m "New App: Deck Desktop"
git push origin deck-desktop
```

提交前须知：

- 构建只依赖 `flutter@stable` srclib + 仓库内 `pubspec.lock`，`macos/` 目录在构建时删掉；
  签名由 F-Droid 用自己的密钥重签，仓库里的 `release` 签名配置在 CI 之外不影响构建。
- 版本条目里的 `commit:` 必须能解析到 tag：发版后先 `git push --tags`，再提 MR。
- 截图放在 `fastlane/metadata/android/{en-US,zh-CN}/images/phoneScreenshots/1..5.png`，
  尺寸 1080×2340（要求 320–3840px）。
- F-Droid 会跑病毒/跟踪器扫描：工程里没有专有依赖，SQLite 走系统实现，不再打包 `libsqlite3.so`。
- `AntiFeatures` 目前为空；如果以后加了非自由组件，记得补这一项。
