#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ian Zhi
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# 给构建/发布步骤计时，结果落到 build/step-timing.tsv，随时能看哪一步最费时间。
#
# 用法：
#   tools/step-timer.sh analyze -- flutter analyze lib
#   tools/step-timer.sh test    -- flutter test
#   tools/step-timer.sh apk     -- flutter build apk --release
#   tools/step-timer.sh --report          # 按耗时倒序列出已有记录
#   tools/step-timer.sh --reset           # 清空记录
#
# 命令在哪个目录跑都行：脚本会切到仓库根。记录格式为
#   时间戳 \t 标签 \t 秒 \t 退出码
# 失败（非 0）也照常记录并带出退出码，方便看出是哪一步挂了再重跑。

set -uo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

log_dir="build"
log_file="$log_dir/step-timing.tsv"

usage() {
  sed -n '5,18p' "$0" | sed 's/^# \{0,1\}//'
}

report() {
  if [ ! -s "$log_file" ]; then
    echo "还没有记录（$log_file 不存在或为空）。先跑一步，例如："
    echo "  tools/step-timer.sh analyze -- flutter analyze lib"
    return 0
  fi
  # 同一标签跑过多次时取最近一次，避免重跑把表撑乱
  awk -F'\t' '
    { key = $2; if ($1 >= last[key]) { last[key] = $1; sec[key] = $3; code[key] = $4 } }
    END {
      printf "%-22s %10s  %s\n", "步骤", "耗时", "退出码"
      for (k in sec) printf "%-22s %9.1fs  %s\n", k, sec[k], code[k]
    }
  ' "$log_file" | { read -r header; echo "$header"; sort -k2 -nr; }
}

if [ "${1:-}" = "--report" ]; then report; exit 0; fi
if [ "${1:-}" = "--reset" ]; then rm -f "$log_file"; echo "已清空 $log_file"; exit 0; fi

label="${1:-}"
shift || true
if [ -z "$label" ] || [ "${1:-}" != "--" ] || [ $# -lt 2 ]; then
  usage
  exit 2
fi
shift  # 丢掉 `--`

mkdir -p "$log_dir"
start=$(date +%s)
"$@"
code=$?
elapsed=$(( $(date +%s) - start ))
printf '%s\t%s\t%s\t%s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$label" "$elapsed" "$code" >> "$log_file"
printf '[timer] %s 用时 %ss，退出码 %s\n' "$label" "$elapsed" "$code"
exit $code
