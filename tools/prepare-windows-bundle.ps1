# SPDX-FileCopyrightText: 2026 Ian Zhi
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# 把 flutter build windows 的产物整理成可解压即用的 zip。
#
#   powershell -File tools/prepare-windows-bundle.ps1 -Version 0.4.0
#
# 两件事：
#   1) sqflite_common_ffi 在 Windows 上要靠 sqlite3.dll（Windows 不自带），
#      所以从 sqlite.org 拉一份官方的 x64 dll 放在 exe 旁边。链接从下载页
#      里现抓，免得写死年份/版本后过期。
#   2) 打包成 zip 并给出 sha256，跟 macOS 的 dmg 校验和同一个口径。
param(
  [Parameter(Mandatory = $true)][string]$Version,
  [string]$OutDir = "build"
)

$ErrorActionPreference = "Stop"

$release = "build/windows/x64/runner/Release"
if (-not (Test-Path "$release/flutter_nc_deck.exe")) {
  throw "找不到 $release/flutter_nc_deck.exe（先跑 flutter build windows --release）"
}

# ── sqlite3.dll ───────────────────────────────────────────────
if (-not (Test-Path "$release/sqlite3.dll")) {
  Write-Host "下载 sqlite3.dll…"
  # PowerShell 7 的 Invoke-WebRequest 不再解析 HTML，.Links 是空的，
  # 所以直接从页面正文里正则抓下载路径。
  $html = (Invoke-WebRequest -UseBasicParsing "https://www.sqlite.org/download.html").Content
  $href = [regex]::Match($html, '\d{4}/sqlite-dll-win-x64-\d+\.zip').Value
  if (-not $href) { throw "没能从 sqlite.org 找到 win-x64 的 dll 包" }

  $zip = Join-Path $env:TEMP "sqlite-dll-win-x64.zip"
  Invoke-WebRequest -UseBasicParsing "https://www.sqlite.org/$href" -OutFile $zip
  $tmp = Join-Path $env:TEMP ("sqlite-" + [guid]::NewGuid().ToString("N"))
  Expand-Archive -Path $zip -DestinationPath $tmp -Force
  Copy-Item "$tmp/sqlite3.dll" "$release/sqlite3.dll"
  Remove-Item $tmp -Recurse -Force
}

# ── 打包 ─────────────────────────────────────────────────────
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$out = Join-Path $OutDir "Deck-Desktop-$Version-windows-x64.zip"
if (Test-Path $out) { Remove-Item $out -Force }
Compress-Archive -Path "$release/*" -DestinationPath $out

$hash = (Get-FileHash $out -Algorithm SHA256).Hash.ToLower()
"$hash  $(Split-Path $out -Leaf)" | Out-File "$out.sha256" -Encoding ascii

Write-Host "zip=$out"
