# SPDX-FileCopyrightText: 2026 Ian Zhi
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# 把 flutter build windows 的产物打成 Inno Setup 安装包，并给出 sha256。
#
#   powershell -File tools/make-windows-installer.ps1 -Version 0.4.8
#
# 前提：先跑过 prepare-windows-bundle.ps1（它负责把 sqlite3.dll 放进 Release
# 目录），并且本机有 Inno Setup 6（ISCC.exe）。CI 里用 choco install innosetup。

param(
  [Parameter(Mandatory = $true)][string]$Version,
  [string]$BundleDir = "build/windows/x64/runner/Release",
  [string]$OutDir = "build"
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path "$BundleDir/flutter_nc_deck.exe")) {
  throw "找不到 $BundleDir/flutter_nc_deck.exe（先跑 flutter build windows --release）"
}
if (-not (Test-Path "$BundleDir/sqlite3.dll")) {
  throw "找不到 $BundleDir/sqlite3.dll（先跑 tools/prepare-windows-bundle.ps1）"
}

# ── 找 ISCC.exe ──────────────────────────────────────────────
$iscc = (Get-Command ISCC.exe -ErrorAction SilentlyContinue)?.Source
if (-not $iscc) {
  $candidates = @(
    "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
    "$env:ProgramFiles\Inno Setup 6\ISCC.exe",
    "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe"
  )
  $iscc = $candidates | Where-Object { Test-Path $_ } | Select-Object -First 1
}
if (-not $iscc) { throw "找不到 Inno Setup 6 的 ISCC.exe，先装 Inno Setup" }
Write-Host "ISCC=$iscc"

# ── 编译 ─────────────────────────────────────────────────────
$iss = Join-Path $PSScriptRoot "windows/deck-desktop.iss"
$bundleAbs = (Resolve-Path $BundleDir).Path

& $iscc "/DAppVersion=$Version" "/DBundleDir=$bundleAbs" $iss 2>&1 | Tee-Object -Variable isccOut | Write-Host
if ($LASTEXITCODE -ne 0) {
  # CI 里看不到完整日志，把最后几行塞进注解，方便一眼定位
  $tail = ($isccOut | Out-String) -split "`r?`n" | Where-Object { $_ -match '\S' } | Select-Object -Last 5
  Write-Host "::error title=iscc::$((Get-Item $iscc).VersionInfo.ProductVersion) | $($tail -join ' / ')"
  throw "ISCC 编译失败（exit $LASTEXITCODE）"
}

$setup = Join-Path $OutDir "Deck-Desktop-$Version-windows-x64-setup.exe"
if (-not (Test-Path $setup)) { throw "没打出 $setup" }

$hash = (Get-FileHash $setup -Algorithm SHA256).Hash.ToLower()
"$hash  $(Split-Path $setup -Leaf)" | Out-File "$setup.sha256" -Encoding ascii

$size = (Get-Item $setup).Length
Write-Host "setup=$setup  bytes=$size  sha256=$hash"
