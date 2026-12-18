[CmdletBinding()]
param(
  [string]$ServerPath,
  [string]$LegacyServerPath,
  [switch]$All,
  [string]$TestPath = 'test/data/sync/planning_integration_test.dart'
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$work = Join-Path $root ('.ccs-temp\p4-tests-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$started = [System.Collections.Generic.List[System.Diagnostics.Process]]::new()
$old = @{}
$labProcess = $null
$labFolder = Join-Path $work 'p4-data'
$isolated = @('ADMIN_USERNAME','ADMIN_PASSWORD','JWT_SECRET','SMTP_HOST','SMTP_PORT','SMTP_FROM','SMTP_FROM_NAME','SMTP_USERNAME','SMTP_PASSWORD','SMTP_TLS_MODE','TLS_CERT_FILE','TLS_KEY_FILE','TRUSTED_PROXY_CIDRS','PLANTREE_INSECURE_HTTP')
$keys = $isolated + @('PORT','DATA_DIR','BIND_HOST','ALLOW_REGISTRATION','REQUIRE_EMAIL_VERIFICATION','PLANTREE_TEST_SERVER','PLANTREE_TEST_LEGACY_SERVER','PLANTREE_TEST_PLANNING_SERVER','PLANTREE_TEST_EDITOR_SERVER','PLANTREE_TEST_LAB_PASSWORD','PLANTREE_TEST_LAB_ROOT')
foreach ($key in $keys) { $old[$key] = [Environment]::GetEnvironmentVariable($key) }

function Start-PlanningFixture([string]$name,[string]$file) {
  $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
  $listener.Start()
  $env:PORT = [string]$listener.LocalEndpoint.Port
  $listener.Stop()
  $env:DATA_DIR = Join-Path $work $name
  $url = "http://127.0.0.1:$env:PORT"
  $process = Start-Process -FilePath $file -WorkingDirectory $work -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $work "$name-out.log") -RedirectStandardError (Join-Path $work "$name-err.log")
  $started.Add($process)
  for ($attempt=0; $attempt -lt 40 -and !$process.HasExited; $attempt++) {
    try {
      $health = Invoke-RestMethod "$url/api/v1/health" -TimeoutSec 2
      if ($health.status -eq 'ok') { return $url }
    } catch { Start-Sleep -Milliseconds 250 }
  }
  throw "Failed to start isolated $name server"
}

Push-Location -LiteralPath $root
try {
  if (!$ServerPath) {
    $ServerPath = Join-Path $work 'plantree-test.exe'
    go -C server build -mod=readonly -o $ServerPath ./cmd/plantree-server
    if ($LASTEXITCODE) { throw 'Unable to build local test server' }
  }
  # PowerShell can coerce $null to an empty .NET string. An empty JWT_SECRET
  # counts as a configured key. The environment provider removes it instead.
  foreach ($key in $isolated) { Set-Item -LiteralPath "Env:\$key" -Value $null }
  $env:BIND_HOST = '127.0.0.1'
  $env:ALLOW_REGISTRATION = 'true'
  $env:REQUIRE_EMAIL_VERIFICATION = 'false'
  $env:PLANTREE_TEST_PLANNING_SERVER = Start-PlanningFixture 'planning' (Resolve-Path -LiteralPath $ServerPath).Path
  $env:PLANTREE_TEST_EDITOR_SERVER = Start-PlanningFixture 'editor' (Resolve-Path -LiteralPath $ServerPath).Path
  # Leave the production request limits intact. Full V2 regression and P4
  # protocol tests use distinct accounts, independent ports and fresh stores.
  $env:PLANTREE_TEST_SERVER = if ($All) {
    Start-PlanningFixture 'current' (Resolve-Path -LiteralPath $ServerPath).Path
  } else { $env:PLANTREE_TEST_PLANNING_SERVER }
  $env:PLANTREE_TEST_LEGACY_SERVER = $null
  if ($LegacyServerPath) {
    $env:PLANTREE_TEST_LEGACY_SERVER = Start-PlanningFixture 'legacy' (Resolve-Path -LiteralPath $LegacyServerPath).Path
  }
  $paths = @($TestPath)
  if ($All -or $TestPath -like '*planning_lab_recovery_test.dart' -or $TestPath -like '*planning_integration_test.dart') {
    # Exercise the shipped launcher and its recovery commands in a fresh
    # directory. Do not start desktop windows during Flutter tests.
    $launcher = Join-Path $work 'start_planning_preview.ps1'
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'start_planning_preview.ps1') -Destination $launcher
    Copy-Item -LiteralPath $ServerPath -Destination (Join-Path $work 'plantree-lab-server.exe')
    $env:PLANTREE_TEST_LAB_PASSWORD = [guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')
    $env:PLANTREE_TEST_LAB_ROOT = $labFolder
    # Keep the child on the same PowerShell edition as the inherited module path.
    $shellName = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
    $labProcess = Start-Process -FilePath (Join-Path $PSHOME $shellName) -WindowStyle Hidden -PassThru -WorkingDirectory $work -ArgumentList @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',('"' + $launcher + '"'),'-TestService') -RedirectStandardError (Join-Path $work 'lab-err.log') -RedirectStandardOutput (Join-Path $work 'lab-out.log')
    $portFile = Join-Path $labFolder 'test.port'
    for ($i=0; $i -lt 120 -and !$labProcess.HasExited -and !(Test-Path -LiteralPath $portFile); $i++) {
      Start-Sleep -Milliseconds 250
    }
    if ($labProcess.HasExited -or !(Test-Path -LiteralPath $portFile)) { throw 'Isolated restore fixture failed to start' }
    if ($TestPath -like '*planning_integration_test.dart') { $paths += 'test/data/sync/planning_lab_recovery_test.dart' }
  }
  if ($All) { $paths = @() }
  flutter test --no-pub --reporter expanded @paths
  if ($LASTEXITCODE) { throw 'Flutter test failed' }
} finally {
  if ($null -ne $labProcess -and !$labProcess.HasExited -and (Test-Path -LiteralPath $labFolder)) {
    [IO.File]::WriteAllText((Join-Path $labFolder 'test.stop'),'stop')
    if (!$labProcess.WaitForExit(30000)) { Write-Warning 'Restore fixture is still closing.' }
  }
  foreach ($process in $started) {
    if (!$process.HasExited) { Stop-Process -Id $process.Id -ErrorAction SilentlyContinue }
  }
  foreach ($key in $keys) { Set-Item -LiteralPath "Env:\$key" -Value $old[$key] }
  Pop-Location
}
