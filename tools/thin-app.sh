#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ian Zhi
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# 把 Flutter 构建出的「通用（arm64 + x86_64）」.app 瘦成单一架构。
#
# 为什么不用 xcodebuild 分架构编译：
# `flutter build macos` 只出通用包，没有 --arch 参数；改成直接调 xcodebuild
# 就要自己管 Flutter 的构建脚本与产物路径，容易和 flutter 工具链的更新对不上。
# 这里做的是「编译一次、按需切架构」——产物是同一个二进制，只是去掉另一份 slice，
# 对 Dart AOT 代码没有区别（AOT 就是按架构分别编好的，本来就是两份）。
#
# 用法：tools/thin-app.sh <path/to/App.app> <arm64|x86_64> <out.app>
set -euo pipefail

SRC="${1:?用法: tools/thin-app.sh <App.app> <arm64|x86_64> <out.app>}"
ARCH="${2:?缺少架构（arm64 或 x86_64）}"
OUT="${3:?缺少输出路径}"

[ -d "$SRC" ] || { echo "找不到应用包: $SRC" >&2; exit 1; }
case "$ARCH" in
  arm64 | x86_64) ;;
  *) echo "架构只支持 arm64 / x86_64，收到：$ARCH" >&2; exit 1 ;;
esac
case "$OUT" in
  *.app) ;;
  *) echo "输出路径要以 .app 结尾: $OUT" >&2; exit 1 ;;
esac
# 名字必须和源一样：这个 .app 是要替换 /Applications 里那一份的，
# 改名会让用户装出「Deck Desktop x64.app」这种第二个应用，自动更新也对不上。
[ "$(basename "$OUT")" = "$(basename "$SRC")" ] ||
  { printf '输出名必须和源一致（%s），收到 %s\n' "$(basename "$SRC")" "$(basename "$OUT")" >&2; exit 1; }

rm -rf "$OUT"
mkdir -p "$(dirname "$OUT")"
# ditto 保留符号链接与扩展属性，cp -R 在 .app 上容易把 framework 的链接拷坏
ditto "$SRC" "$OUT"

thinned=0
removed=0
while IFS= read -r -d '' f; do
  # lipo -archs 只对 Mach-O 有意义，其它文件（plist、资源）直接跳过
  archs="$(lipo -archs "$f" 2>/dev/null)" || continue
  [ -n "$archs" ] || continue
  case " $archs " in
    *" $ARCH "*)
      if [ "$(echo "$archs" | wc -w | tr -d ' ')" -gt 1 ]; then
        lipo "$f" -thin "$ARCH" -output "$f.thin"
        mv "$f.thin" "$f"
        thinned=$((thinned + 1))
      fi
      ;;
    *)
      # Flutter 会给 Intel 用户塞一份 Swift 运行时 dylib（libswift*.dylib），
      # 只有 x86_64 切片 —— 它们在 arm64 上由系统提供，属于 Intel 回部署用的，
      # 切 arm64 时直接删掉（约 11 MB）。其它文件缺目标架构就是真出问题了。
      case "$f" in
        */Contents/Frameworks/libswift*.dylib)
          rm -f "$f"
          removed=$((removed + 1))
          ;;
        *)
          printf '缺少 %s 架构: %s（只有 %s）\n' "$ARCH" "$f" "$archs" >&2
          exit 1
          ;;
      esac
      ;;
  esac
done < <(find "$OUT" -type f -print0)

[ "$thinned" -gt 0 ] || { echo "一个二进制都没切，产物可能已经是单架构" >&2; }

# 关键二进制必须真的只有目标架构，否则就是切歪了
MAIN="$OUT/Contents/MacOS/$(basename "$OUT" .app)"
for key in "$MAIN" \
           "$OUT/Contents/Frameworks/App.framework/Versions/A/App" \
           "$OUT/Contents/Frameworks/FlutterMacOS.framework/Versions/A/FlutterMacOS"; do
  [ -f "$key" ] || continue
  got="$(lipo -archs "$key" 2>/dev/null || echo '?')"
  [ "$got" = "$ARCH" ] || { printf '架构不对: %s 是 %s，期望 %s\n' "$key" "$got" "$ARCH" >&2; exit 1; }
done

# lipo 改过二进制，原有签名全部失效，重新 ad-hoc 签（和工程里的 CODE_SIGN_IDENTITY = "-" 一致）
codesign --force --deep --sign - "$OUT" 2>/dev/null
codesign --verify --deep "$OUT" || { echo "重新签名后校验失败: $OUT" >&2; exit 1; }

printf '已瘦到 %s：切片 %s 个，删除另一架构专用文件 %s 个\n' "$ARCH" "$thinned" "$removed"
du -sh "$OUT"
