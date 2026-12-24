#!/usr/bin/env bash
# 重新生成手机截图并装进 fastlane（F-Droid 的 phoneScreenshots）。
#   bash tools/screenshots/install.sh
set -euo pipefail
cd "$(dirname "$0")/../.."

~/flutter/bin/flutter --no-version-check test tools/screenshots/export_screens_test.dart

# 序号就是商店里的展示顺序：看板 → 我的一天 → 通知 → 到期 → 我的
names=(board myday notifications due me)
for pair in zh:zh-CN en:en-US; do
  src=${pair%%:*}
  locale=${pair##*:}
  dest="fastlane/metadata/android/$locale/images/phoneScreenshots"
  mkdir -p "$dest"
  i=1
  for n in "${names[@]}"; do
    cp "tools/screenshots/out/${src}_${n}.png" "$dest/$i.png"
    i=$((i + 1))
  done
done
echo "装好了："
ls -l fastlane/metadata/android/*/images/phoneScreenshots
