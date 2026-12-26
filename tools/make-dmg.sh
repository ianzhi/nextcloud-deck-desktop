#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ian Zhi
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# 把 build 出来的 .app 打成可分发的 DMG（拖进「应用程序」的那种）。
#
# 用法：tools/make-dmg.sh <path/to/App.app> <version> [out-dir] [arch]
#   arch 省略 → Deck-Desktop-<version>-macos.dmg（通用包，给还在用旧版客户端的用户）
#   arch=arm64 → Deck-Desktop-<version>-macos-arm64.dmg（Apple 芯片）
#   arch=x86_64 → Deck-Desktop-<version>-macos-x64.dmg（Intel 机器）
# 产物：<out-dir>/Deck-Desktop-<version>-macos[-<suffix>].dmg 与同名 .sha256
set -euo pipefail

APP_PATH="${1:?用法: tools/make-dmg.sh <App.app> <version> [out-dir]}"
VERSION="${2:?缺少版本号}"
OUT_DIR="${3:-.}"
ARCH="${4:-}"

case "$ARCH" in
  ''|arm64|x86_64) ;;
  *) echo "架构只支持 arm64 / x86_64，收到：$ARCH" >&2; exit 1 ;;
esac
# 文件名用 x64：用户看「de-mac」分区时 x86_64 太长
SUFFIX=""
[ -n "$ARCH" ] && SUFFIX="-$([ "$ARCH" = "x86_64" ] && echo x64 || echo "$ARCH")"

[ -d "$APP_PATH" ] || { echo "找不到应用包: $APP_PATH" >&2; exit 1; }
case "$APP_PATH" in
  *.app) ;;
  *) echo "给的是目录但不以 .app 结尾: $APP_PATH" >&2; exit 1 ;;
esac
APP_NAME="$(basename "$APP_PATH" .app)"
STAGE="$(mktemp -d)/dmg"
mkdir -p "$STAGE" "$OUT_DIR"

# 拷进暂存目录再打包：不要直接对 build 产物操作，hdiutil 会顺手改权限
cp -R "$APP_PATH" "$STAGE/"
chmod -R a+rX "$STAGE/$APP_NAME.app"
xattr -cr "$STAGE/$APP_NAME.app" 2>/dev/null || true

# 未公证的应用，第一次打开会被 Gatekeeper 拦，把放行办法写在盘里省得去翻 README
cat > "$STAGE/打开前先读我.txt" <<'TXT'
__APP__ __VERSION__ (macOS __ARCH__)

安装
  把 __APP__.app 拖到右边的「Applications」文件夹，
  或者双击它、按提示确认即可。

第一次打开被系统拦下
  这个版本没有做 Apple 公证（个人项目，$99/年 的开发者账号没买），
  系统会说「已损坏」或「无法验证开发者」，不是文件坏了。

  办法一：在「应用程序」里找到它，按住 Control 点图标 →「打开」→ 再点「打开」。
  办法二：打开「终端」执行下面这行，之后就能正常双击：

    xattr -dr com.apple.quarantine "/Applications/__APP__.app"

  只需要做一次。

源码与问题反馈
  https://github.com/ianzhi/nextcloud-deck-desktop
TXT

ARCH_NOTE="${ARCH:-通用（兼容 Apple 芯片与 Intel）}"
sed -i '' "s/__APP__/$APP_NAME/g; s/__VERSION__/$VERSION/g; s|__ARCH__|$ARCH_NOTE|g" "$STAGE/打开前先读我.txt"

ln -s /Applications "$STAGE/Applications"

OUT="$OUT_DIR/Deck-Desktop-${VERSION}-macos${SUFFIX}.dmg"
rm -f "$OUT"
# UDZO = 压缩只读，HFS+ 保证在旧系统上挂载正常
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$STAGE" \
  -fs HFS+ \
  -format UDZO \
  -imagekey zlib-level=9 \
  -ov \
  "$OUT" >/dev/null

rm -rf "$(dirname "$STAGE")"
shasum -a 256 "$OUT" | tee "$OUT.sha256"
du -h "$OUT"
