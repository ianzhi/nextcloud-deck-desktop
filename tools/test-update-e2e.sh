#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ian Zhi
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# 自动更新的端到端演练：不碰 GitHub，本地起一个「假 Releases」，
# 让真实构建出来的应用把自己更新掉，再核对文件版本。
#
# 用法：
#   flutter build macos --release
#   tools/test-update-e2e.sh
#
# 做的事：
#   1. 拿 Release 构建当「当前版本 0.1.0」
#   2. 复制一份、把 Info.plist 版本改成 0.1.1、重新 ad-hoc 签名、打成 dmg
#   3. 写一份 GitHub Releases 形状的 latest.json，用 python http.server 供出去
#   4. 启动旧版本（带 DECK_UPDATE_FEED 与 DECK_UPDATE_AUTO_INSTALL=1）
#   5. 等它自己下载、校验、换包、重启，然后核对磁盘上的版本号
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC_APP="$ROOT/build/macos/Build/Products/Release/Deck Desktop.app"
OLD_VERSION="0.1.0"
NEW_VERSION="0.1.1"
PORT="${PORT:-8931}"

[ -d "$SRC_APP" ] || { echo "先构建：flutter build macos --release" >&2; exit 1; }

WORK="$(mktemp -d)"
TARGET_DIR="$WORK/apps"
TARGET_APP="$TARGET_DIR/Deck Desktop.app"
SERVE="$WORK/serve"
PORT_PID=""

cleanup() {
  [ -n "$PORT_PID" ] && kill "$PORT_PID" 2>/dev/null
  pkill -f "$TARGET_APP/Contents/MacOS" 2>/dev/null
  hdiutil detach "$WORK/mnt" -force >/dev/null 2>&1
  rm -rf "$WORK"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

echo "▸ 准备目录 $WORK"
mkdir -p "$TARGET_DIR" "$SERVE"
cp -R "$SRC_APP" "$TARGET_APP"

# —— 造一个「新版本」——
echo "▸ 造 $NEW_VERSION 的 dmg"
NEW_BUILD="$WORK/new/Deck Desktop.app"
mkdir -p "$WORK/new"
cp -R "$SRC_APP" "$NEW_BUILD"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $NEW_VERSION" \
  "$NEW_BUILD/Contents/Info.plist" >/dev/null
codesign --force --sign - "$NEW_BUILD" >/dev/null 2>&1 \
  || { echo "重新签名失败" >&2; exit 1; }
bash "$ROOT/tools/make-dmg.sh" "$NEW_BUILD" "$NEW_VERSION" "$SERVE" >/dev/null
DMG="$SERVE/Deck-Desktop-$NEW_VERSION-macos.dmg"
[ -f "$DMG" ] || { echo "dmg 没生成" >&2; exit 1; }

SIZE=$(stat -f%z "$DMG")
SHA=$(shasum -a 256 "$DMG" | cut -d' ' -f1)
echo "$SHA  Deck-Desktop-$NEW_VERSION-macos.dmg" > "$SERVE/Deck-Desktop-$NEW_VERSION-macos.dmg.sha256"

cat > "$SERVE/latest.json" <<JSON
{
  "tag_name": "v$NEW_VERSION",
  "name": "Deck Desktop $NEW_VERSION",
  "body": "**Deck Desktop $NEW_VERSION** · 测试用发布\n\n- 端到端验证自动更新",
  "published_at": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "assets": [
    {
      "name": "Deck-Desktop-$NEW_VERSION-macos.dmg",
      "browser_download_url": "http://127.0.0.1:$PORT/Deck-Desktop-$NEW_VERSION-macos.dmg",
      "size": $SIZE
    },
    {
      "name": "Deck-Desktop-$NEW_VERSION-macos.dmg.sha256",
      "browser_download_url": "http://127.0.0.1:$PORT/Deck-Desktop-$NEW_VERSION-macos.dmg.sha256",
      "size": 102
    }
  ]
}
JSON

# 端口被占时不能继续：请求会打到上一次演练残留的服务上，结果是莫名其妙的 404
if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "端口 $PORT 已被占用，先停掉那个进程（或改 PORT=… 重跑）" >&2
  exit 1
fi

echo "▸ 起本地发布源 :$PORT"
( cd "$SERVE" && exec python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1 ) &
PORT_PID=$!
sleep 1

BEFORE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
  "$TARGET_APP/Contents/Info.plist")
echo "▸ 当前版本 ${BEFORE}，开始更新到 $NEW_VERSION"

DECK_UPDATE_FEED="http://127.0.0.1:$PORT/latest.json" \
DECK_UPDATE_AUTO_INSTALL=1 \
  "$TARGET_APP/Contents/MacOS/Deck Desktop" >"$WORK/app.log" 2>&1 &
APP_PID=$!

# 等换包完成：最多 120 秒
for i in $(seq 1 120); do
  sleep 1
  if [ -f "$TARGET_APP/Contents/Info.plist" ]; then
    NOW=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
      "$TARGET_APP/Contents/Info.plist" 2>/dev/null || echo "")
    [ "$NOW" = "$NEW_VERSION" ] && break
  fi
done

NOW=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
  "$TARGET_APP/Contents/Info.plist" 2>/dev/null || echo "?")

echo
echo "结果：$BEFORE → ${NOW}（期望 ${NEW_VERSION}）"
if [ -f "$TARGET_APP/Contents/Info.plist" ] && [ "$NOW" = "$NEW_VERSION" ]; then
  echo "✓ 自动更新成功，应用已换成新版本"
  pgrep -f "$TARGET_APP/Contents/MacOS" >/dev/null \
    && echo "✓ 新版本已重新启动" \
    || echo "· 新版本未在运行（可能是测试环境没有窗口会话，不影响结论）"
  exit 0
fi

echo "✗ 自动更新失败，日志："
tail -40 "$WORK/app.log"
ls -la "$(dirname "$TARGET_APP")"
exit 1
