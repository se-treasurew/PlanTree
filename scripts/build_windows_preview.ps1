[CmdletBinding()]
param(
  [switch]$CreateShortcut
)

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$buildName = [Guid]::NewGuid().ToString('N')
$previewRoot = Join-Path $repoRoot ".ccs-temp\windows-previews\$buildName"
New-Item -ItemType Directory -Path $previewRoot -Force | Out-Null

foreach ($entry in @('.metadata', 'analysis_options.yaml', 'pubspec.yaml', 'pubspec.lock', 'assets', 'lib')) {
  Copy-Item -LiteralPath (Join-Path $repoRoot $entry) -Destination $previewRoot -Recurse
}

# Give Flutter a fresh native build directory while leaving the V1 runner and
# the native files generated in the main checkout available to that checkout.
$windowsDir = Join-Path $previewRoot 'windows'
$flutterDir = Join-Path $windowsDir 'flutter'
New-Item -ItemType Directory -Path $flutterDir -Force | Out-Null
$sourceWindows = Join-Path $repoRoot 'windows'
Get-ChildItem -LiteralPath $sourceWindows -Force |
  Where-Object Name -NE 'flutter' |
  Copy-Item -Destination $windowsDir -Recurse
Get-ChildItem -LiteralPath (Join-Path $sourceWindows 'flutter') -Force |
  Where-Object Name -NE 'ephemeral' |
  Copy-Item -Destination $flutterDir -Recurse

Push-Location -LiteralPath $previewRoot
try {
  & flutter pub get --enforce-lockfile
  if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed ($LASTEXITCODE)." }
  & flutter build windows --release --no-pub --dart-define=PLANTREE_ENV=dev
  if ($LASTEXITCODE -ne 0) { throw "Windows preview build failed ($LASTEXITCODE)." }
} finally {
  Pop-Location
}

$runner = Join-Path $previewRoot 'build\windows\x64\runner\Release\plantree.exe'
if (-not (Test-Path -LiteralPath $runner -PathType Leaf)) {
  throw "Windows preview executable was not found at $runner."
}

if ($CreateShortcut) {
  $shell = New-Object -ComObject WScript.Shell
  $shortcut = $shell.CreateShortcut((Join-Path $repoRoot 'PlanTree-V2.lnk'))
  $shortcut.TargetPath = $runner
  $shortcut.WorkingDirectory = Split-Path -Parent $runner
  $shortcut.Description = 'PlanTree V2 development sandbox'
  $shortcut.Save()
}

Write-Output $runner
