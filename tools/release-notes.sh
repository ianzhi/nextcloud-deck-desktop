#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ian Zhi
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# 打印「自上个 tag 以来」的变更清单，用来写 tag 说明。
#
# 用法：
#   tools/release-notes.sh            # 从最近的 tag 到 HEAD
#   tools/release-notes.sh v0.2.1     # 从指定 tag 到 HEAD
#   tools/release-notes.sh v0.2.1 v0.2.2
#
# 打完 tag 之后必须写清楚这批变更（用户要求）：直接拿这里的输出改成人话，
# 贴进 `git tag -a vX.Y.Z -F` 的说明里。
#
# 注意：macOS 自带的是 bash 3.2，没有关联数组，所以这里用 case 而不是
# declare -A。

set -euo pipefail

from="${1:-$(git describe --tags --abbrev=0)}"
to="${2:-HEAD}"

title_of() {
  case "$1" in
    feat) echo "新功能" ;;
    fix) echo "修复" ;;
    perf) echo "性能" ;;
    refactor) echo "重构" ;;
    build) echo "构建" ;;
    chore) echo "杂项" ;;
    test) echo "测试" ;;
    docs) echo "文档" ;;
    *) echo "" ;;
  esac
}

echo "## 自 ${from} 以来的变更（${from}..${to}）"
echo

for key in feat fix perf refactor build test chore docs; do
  lines=$(git log --no-merges --pretty=format:'%s' "${from}..${to}" \
    | grep -E "^${key}(\(|:|：)" || true)
  if [ -n "$lines" ]; then
    echo "### $(title_of "$key")"
    echo "$lines" | sed -E 's/^/ - /'
    echo
  fi
done

other=$(git log --no-merges --pretty=format:'%s' "${from}..${to}" \
  | grep -vE '^(feat|fix|perf|refactor|build|chore|test|docs)(\(|:|：)' || true)
if [ -n "$other" ]; then
  echo "### 其他"
  echo "$other" | sed -E 's/^/ - /'
  echo
fi

echo "---"
echo "提交数：$(git rev-list --count "${from}..${to}")"
