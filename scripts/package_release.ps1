<#
.SYNOPSIS
  Packages PlanTree Windows x64 Release into:
  1) Inno Setup single-file installer (.exe)
  2) Green portable archive (.zip)
  3) SHA256SUMS.txt checksum manifest
#>
[CmdletBinding()]
param(
  [switch]$SkipBuild,
  [string]$Version
)

$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$pubspecPath = Join-Path $repoRoot 'pubspec.yaml'
$releaseDir = Join-Path $repoRoot 'build\windows\x64\runner\Release'
$distDir = Join-Path $repoRoot 'dist'
$issPath = Join-Path $repoRoot 'installer\plantree.iss'
$guidePath = Join-Path $repoRoot '对外使用文档.md'

if (-not $Version) {
  $verLine = Select-String -Path $pubspecPath -Pattern '^\s*version:\s*([0-9]+\.[0-9]+\.[0-9]+)' | Select-Object -First 1
  if (-not $verLine) {
    throw "Unable to parse semantic version from $pubspecPath"
  }
  $Version = $verLine.Matches[0].Groups[1].Value
}

Write-Host "=== PlanTree Release Packager (v$Version) ===" -ForegroundColor Cyan

if (-not $SkipBuild) {
  $running = Get-Process -Name 'plantree' -ErrorAction SilentlyContinue
  if ($running) {
    throw "plantree.exe is currently running (PID: $($running.Id -join ', ')). Please exit PlanTree before rebuilding."
  }
  Write-Host "[1/4] Building Flutter Windows Release..."
  Push-Location $repoRoot
  try {
    & flutter build windows --release "--dart-define=PLANTREE_VERSION=$Version"
    if ($LASTEXITCODE -ne 0) {
      throw "flutter build windows --release failed with exit code $LASTEXITCODE"
    }
  } finally {
    Pop-Location
  }
} else {
  Write-Host "[1/4] Skipping flutter build (-SkipBuild)."
}

$exePath = Join-Path $releaseDir 'plantree.exe'
$appSoPath = Join-Path $releaseDir 'data\app.so'
if (-not (Test-Path $exePath) -or -not (Test-Path $appSoPath)) {
  throw "Release artifacts missing under $releaseDir. Run without -SkipBuild first."
}

New-Item -ItemType Directory -Path $distDir -Force | Out-Null

# Locate Inno Setup 6 compiler (ISCC.exe)
$isccCandidates = @(
  "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
  "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
  "C:\Program Files\Inno Setup 6\ISCC.exe"
)
$isccPath = $isccCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $isccPath) {
  $cmd = Get-Command 'ISCC.exe' -ErrorAction SilentlyContinue
  if ($cmd) { $isccPath = $cmd.Source }
}
if (-not $isccPath) {
  throw "Inno Setup 6 (ISCC.exe) not found. Install via: winget install -e --id JRSoftware.InnoSetup"
}

$setupName = "PlanTree-v$Version-windows-x64-setup.exe"
$setupPath = Join-Path $distDir $setupName
if (Test-Path $setupPath) { Remove-Item $setupPath -Force }

Write-Host "[2/4] Compiling Inno Setup installer ($setupName)..."
& $isccPath "/DMyAppVersion=$Version" "/DReleaseDir=$releaseDir" "/DOutputDir=$distDir" $issPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $setupPath)) {
  throw "ISCC.exe failed to produce $setupPath (exit code $LASTEXITCODE)"
}

# Build portable ZIP with clean PlanTree/ root folder
$portableName = "PlanTree-v$Version-windows-x64-portable.zip"
$portablePath = Join-Path $distDir $portableName
if (Test-Path $portablePath) { Remove-Item $portablePath -Force }

$stageRoot = Join-Path $distDir '_portable_stage'
$stageAppDir = Join-Path $stageRoot 'PlanTree'
if (Test-Path $stageRoot) { Remove-Item $stageRoot -Recurse -Force }
New-Item -ItemType Directory -Path $stageAppDir -Force | Out-Null

Write-Host "[3/4] Assembling Portable ZIP ($portableName)..."
Copy-Item -Path (Join-Path $releaseDir '*') -Destination $stageAppDir -Recurse -Force
if (Test-Path $guidePath) {
  Copy-Item -Path $guidePath -Destination (Join-Path $stageAppDir '使用手册.md') -Force
}

$readmeText = @"
PlanTree v$Version (Windows x64 便携版 / Portable)
==================================================

1. 使用方法
   - 请先将整个压缩包完整解压到任意固定目录（例如 D:\Apps\PlanTree\），不要在压缩包预览窗口中直接双击运行。
   - 双击 PlanTree 目录中的 plantree.exe 即可启动。
   - 请勿将 plantree.exe 单独移出目录（必须与同级 .dll 及 data 文件夹保持在一起）。

2. 数据与升级
   - 任务数据库默认保存在当前用户的「文档」目录（plantree.sqlite），桌面便笺位置保存在 %APPDATA%\PlanTree\。
   - 后续升级直接覆盖本目录文件即可，不会丢失个人任务数据。

3. 系统要求
   - Windows 10 (1903+) 或 Windows 11 (64 位)。
   - 如遇缺失 VCRUNTIME140.dll 提示，安装微软官方 Visual C++ Redistributable (x64) 即可。
"@
[System.IO.File]::WriteAllText((Join-Path $stageAppDir 'README.txt'), $readmeText, [System.Text.UTF8Encoding]::new($true))

$sevenZip = @(
  'C:\Program Files\7-Zip\7z.exe',
  'C:\Program Files (x86)\7-Zip\7z.exe'
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if ($sevenZip) {
  Push-Location $stageRoot
  try {
    & $sevenZip a -tzip -mx=9 $portablePath 'PlanTree' | Out-Null
    if ($LASTEXITCODE -ne 0) {
      throw "7z.exe failed with exit code $LASTEXITCODE"
    }
  } finally {
    Pop-Location
  }
} else {
  Compress-Archive -Path $stageAppDir -DestinationPath $portablePath -CompressionLevel Optimal
}

Remove-Item $stageRoot -Recurse -Force

Write-Host "[4/4] Generating SHA256SUMS.txt..."
$checksumPath = Join-Path $distDir 'SHA256SUMS.txt'
$checksumLines = @($setupPath, $portablePath) | ForEach-Object {
  $hash = (Get-FileHash -Path $_ -Algorithm SHA256).Hash.ToLowerInvariant()
  "$hash  $(Split-Path $_ -Leaf)"
}
[System.IO.File]::WriteAllLines($checksumPath, $checksumLines, [System.Text.UTF8Encoding]::new($false))

Write-Host ""
Write-Host "=== Packaging Complete ===" -ForegroundColor Green
Get-ChildItem $distDir | Select-Object Name, @{Name='SizeMB';Expression={[math]::Round($_.Length / 1MB, 2)}}, LastWriteTime | Format-Table -AutoSize
