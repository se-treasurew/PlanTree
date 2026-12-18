# Quick feedback for selected tests, or a complete workspace preview for acceptance.
[CmdletBinding(DefaultParameterSetName='Quick')]
param(
  [Parameter(Mandatory,ParameterSetName='Quick')]
  [ValidateNotNullOrEmpty()][string[]]$TestPath,
  [Parameter(Mandatory,ParameterSetName='Stage')]
  [ValidateSet('Windows','Both')][string]$Stage,
  [Parameter(ParameterSetName='Stage')][switch]$Offline,
  [Parameter(ParameterSetName='Stage')][switch]$Fresh,
  [Parameter(ParameterSetName='Stage')]
  [string]$LegacyServerPath = '.ccs-temp\plantree-architecture-server.exe'
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$logs = Join-Path $root ('.ccs-temp\checks\' + [guid]::NewGuid().ToString('N').Substring(0,12))

function Invoke-Step([string]$Name, [scriptblock]$Run, [switch]$Tests) {
  $log = Join-Path $logs "$Name.log"
  $timer = [Diagnostics.Stopwatch]::StartNew()
  Write-Host "Running $Name..."
  try {
    # Keep native stderr live. Windows PowerShell 5 can turn redirected
    # Flutter/Java warnings into terminating errors under Stop.
    & $Run | Out-File -LiteralPath $log -Encoding utf8 -Width 4096
    if ($LASTEXITCODE -ne 0) { throw "$Name exited with code $LASTEXITCODE" }
    if ($Tests) {
      $summary = Get-Content -LiteralPath $log -Tail 1
      if ($summary -notmatch '\+\d+: All tests passed!') {
        throw 'Expected a complete test run without skips. Integration tests need isolated services.'
      }
      Write-Host $summary
    }
    Write-Host ('{0} passed ({1:N1}s)' -f $Name,$timer.Elapsed.TotalSeconds)
  } catch {
    if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 15 | Out-Host }
    throw
  }
}

$oldFlutterAnalytics = $env:FLUTTER_SUPPRESS_ANALYTICS
$oldDartAnalytics = $env:DART_SUPPRESS_ANALYTICS
Push-Location -LiteralPath $root
try {
  $env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
  $env:DART_SUPPRESS_ANALYTICS = 'true'
  New-Item -ItemType Directory -Path $logs | Out-Null
  Write-Host "Logs: $logs"
  if ($Stage) {
    $LegacyServerPath = (Resolve-Path -LiteralPath $LegacyServerPath).Path
    Get-Command go -CommandType Application | Out-Null
    $pub = @('pub','get','--enforce-lockfile')
    if ($Offline) { $pub += '--offline' }
    Invoke-Step dependencies { flutter @pub }
  } else {
    foreach ($path in $TestPath) {
      if ($path -notlike '*_test.dart' -or !(Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Specify a Flutter test file: $path"
      }
    }
  }
  Invoke-Step analyze { dart analyze --fatal-infos }
  if (!$Stage) {
    Invoke-Step focused { flutter test --no-pub --reporter expanded @TestPath } -Tests
    return
  }
  Invoke-Step regression {
    & "$PSScriptRoot\test_planning_sync.ps1" -All -LegacyServerPath $LegacyServerPath
  } -Tests
  Invoke-Step isolation {
    flutter test --no-pub --reporter expanded --dart-define=PLANTREE_WORKSPACE_PREVIEW=true test/core/platform/workspace_preview_network_test.dart
  } -Tests
  Invoke-Step preview {
    & "$PSScriptRoot\build_v3_preview.ps1" -CanvasPerformance -Platform $Stage -Offline:$Offline -Fresh:$Fresh
  }
  Get-Content -LiteralPath (Join-Path $logs 'preview.log') |
    Where-Object { $_ -match 'plantree\.exe$|^SHA256\s|^Build directory:' }
} finally {
  $env:FLUTTER_SUPPRESS_ANALYTICS = $oldFlutterAnalytics
  $env:DART_SUPPRESS_ANALYTICS = $oldDartAnalytics
  Pop-Location
}
