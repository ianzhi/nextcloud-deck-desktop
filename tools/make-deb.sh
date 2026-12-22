#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ian Zhi
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# 把 flutter build linux 的产物打成 .deb。
#
#   bash tools/make-deb.sh <bundle 目录> <版本号> <输出目录>
#   bash tools/make-deb.sh build/linux/x64/release/bundle 0.4.0 build
#
# 只在 Linux 上能跑（要 dpkg-deb）。bundle 目录里是 flutter_nc_deck 可执行
# 文件 + data/ + lib/，原样装到 /usr/lib/deck-desktop 下，/usr/bin 里放一个
# 转发的启动脚本——这样 .desktop 里的命令名和可执行文件名可以不一样。
set -euo pipefail

BUNDLE="${1:?用法: make-deb.sh <bundle> <version> <out-dir>}"
VERSION="${2:?缺少版本号}"
OUT_DIR="${3:-build}"

[ -d "$BUNDLE" ] || { echo "找不到 bundle 目录：$BUNDLE" >&2; exit 1; }
[ -x "$BUNDLE/flutter_nc_deck" ] || {
  echo "$BUNDLE 里没有 flutter_nc_deck 可执行文件（先跑 flutter build linux --release）" >&2
  exit 1
}

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PKG="deck-desktop"
ARCH="$(dpkg --print-architecture 2>/dev/null || echo amd64)"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

install -d "$STAGE/DEBIAN" \
  "$STAGE/usr/lib/$PKG" \
  "$STAGE/usr/bin" \
  "$STAGE/usr/share/applications" \
  "$STAGE/usr/share/icons/hicolor/512x512/apps"

cp -R "$BUNDLE"/. "$STAGE/usr/lib/$PKG/"

# 启动脚本：把参数原样交给真正的可执行文件。用 shell 包一层是为了让
# 系统菜单、命令行都统一叫 deck-desktop。
cat > "$STAGE/usr/bin/$PKG" <<'LAUNCHER'
#!/bin/sh
exec /usr/lib/deck-desktop/flutter_nc_deck "$@"
LAUNCHER
chmod 755 "$STAGE/usr/bin/$PKG"

install -m 644 "$ROOT/packaging/linux/$PKG.desktop" \
  "$STAGE/usr/share/applications/$PKG.desktop"
install -m 644 "$ROOT/packaging/linux/deck.png" \
  "$STAGE/usr/share/icons/hicolor/512x512/apps/$PKG.png"

INSTALLED_KB="$(du -sk --exclude=DEBIAN "$STAGE" | cut -f1)"
cat > "$STAGE/DEBIAN/control" <<CONTROL
Package: $PKG
Version: $VERSION
Section: net
Priority: optional
Architecture: $ARCH
Installed-Size: $INSTALLED_KB
Maintainer: Ian Zhi <ianzhi@users.noreply.github.com>
Depends: libgtk-3-0, libsqlite3-0, libayatana-appindicator3-1 | libappindicator3-1, libblkid1, liblzma5, libstdc++6
Recommends: xdg-utils
Homepage: https://github.com/ianzhi/nextcloud-deck-desktop
Description: Nextcloud Deck desktop client
 Deck Desktop is a third-party Nextcloud Deck client: offline first, drag and
 drop card ordering, browser based login with app passwords.
CONTROL

# 记下 LICENSE，发行版打包规矩里通常要带上。
install -m 644 "$ROOT/LICENSE" "$STAGE/usr/share/doc/$PKG/copyright" 2>/dev/null || {
  install -d "$STAGE/usr/share/doc/$PKG"
  cp "$ROOT/LICENSE" "$STAGE/usr/share/doc/$PKG/copyright"
}

mkdir -p "$OUT_DIR"
DEB="$OUT_DIR/Deck-Desktop-${VERSION}-linux-$ARCH.deb"
dpkg-deb --root-owner-group -Zxz --build "$STAGE" "$DEB" >/dev/null
echo "deb=$DEB"
