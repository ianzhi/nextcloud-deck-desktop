#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ian Zhi
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# 生成 GitHub Release 正文：CHANGELOG 里这一版的变更 + 安装说明。
#
# 为什么不在 workflow 里手写正文：之前每个平台各写一段「怎么装」，
# Release 页面上看不到这次到底改了什么；变更内容本来就维护在 CHANGELOG.md，
# 这里直接抽出来用，发布说明和仓库里的更新记录永远是同一份。
#
# 用法：
#   tools/release-body.sh 0.4.13                  # 打到 stdout
#   tools/release-body.sh v0.4.13 > body.md       # tag 名带 v 也认
set -euo pipefail

VERSION="${1:-}"
[ -n "$VERSION" ] || { echo "用法：tools/release-body.sh <版本号，如 0.4.13>" >&2; exit 2; }
VERSION="${VERSION#v}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHANGELOG="$ROOT/CHANGELOG.md"
[ -f "$CHANGELOG" ] || { echo "找不到 $CHANGELOG" >&2; exit 1; }

# 抽 `## [0.4.13] - ...` 到下一个 `## [` 之间的内容（含标题行）。
SECTION="$(awk -v ver="$VERSION" '
  $0 ~ "^## \\[" ver "\\]" { inside = 1; print; next }
  inside && /^## \[/ { exit }
  inside { print }
' "$CHANGELOG")"

if [ -z "$SECTION" ]; then
  SECTION="## $VERSION"$'\n\n'"这一版的具体变更见仓库的 CHANGELOG.md。"
fi

cat <<EOF
$SECTION

## 安装

- **macOS**：按机器芯片选一个，打开后把 \`Deck Desktop.app\` 拖进「应用程序」。
  - Apple 芯片（M1/M2/M3/M4…）：\`Deck-Desktop-$VERSION-macos-arm64.dmg\`
  - Intel 机器：\`Deck-Desktop-$VERSION-macos-x64.dmg\`
  - 不确定或给别人拷：\`Deck-Desktop-$VERSION-macos.dmg\`（通用包，两种机器都能跑，体积大一倍）

  应用为本地签名、未做 Apple 公证，首次打开请右键 →「打开」，或执行
  \`xattr -dr com.apple.quarantine "/Applications/Deck Desktop.app"\`。
- **Android**：按 CPU 架构选一个直接安装（Android 7.0+）。
  - 2017 年以后的手机基本都是 \`-android-arm64.apk\`
  - 老机器（32 位）用 \`-android-armv7.apk\`

  正式签名版可直接覆盖升级；换过签名的版本要先卸载旧版（本地数据会清空）。
- **Windows**：\`-windows-x64-setup.exe\` 双击安装（按用户安装，不弹 UAC），
  或下 zip 解压后运行 \`flutter_nc_deck.exe\`。未做代码签名，SmartScreen 提示时点「仍要运行」。
- **Linux**：\`sudo apt install ./Deck-Desktop-$VERSION-linux-amd64.deb\`，
  需要 GTK3、libsqlite3、ayatana-appindicator。

校验：\`shasum -a 256 -c <文件名>.sha256\`
EOF
