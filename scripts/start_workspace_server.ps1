# Optional workspace test server. Run in a terminal, Ctrl+C to close. Never read .env.
[CmdletBinding()]
param([switch]$Editor, [switch]$Canvas, [switch]$CanvasTools, [switch]$CanvasNavigation, [switch]$CanvasPerformance, [switch]$CanvasDrag)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
if (@($Editor,$Canvas,$CanvasTools,$CanvasNavigation,$CanvasPerformance,$CanvasDrag | Where-Object { $_.IsPresent }).Count -gt 1) { throw 'Choose only one preview' }
$preview = if ($CanvasDrag) { 'PlanTree-P7.5-EdgePan.lnk' } elseif ($CanvasPerformance) { 'PlanTree-P7.4-Performance.lnk' } elseif ($CanvasNavigation) { 'PlanTree-P7.3-Navigation.lnk' } elseif ($CanvasTools) { 'PlanTree-P7.2-Tools.lnk' } elseif ($Canvas) { 'PlanTree-P7.1-Canvas.lnk' } elseif ($Editor) { 'PlanTree-P6-Editor.lnk' } else { 'PlanTree-P5-Workspace.lnk' }
$link = Join-Path $root $preview
if (!(Test-Path -LiteralPath $link)) { throw "Build the Windows preview for $preview first." }
$exe = (New-Object -ComObject WScript.Shell).CreateShortcut($link).TargetPath
$dir = (Get-Item -LiteralPath $exe).Directory
$parent = Join-Path $root '.ccs-temp\v3-previews'
while ($null -ne $dir -and $dir.Parent -and $dir.Parent.FullName -ne $parent) { $dir = $dir.Parent }
if (!$dir -or !$dir.Parent -or $dir.Parent.FullName -ne $parent -or $dir.Name -notmatch '^[a-f0-9]{12}$') {
  throw 'The shortcut must point to a local preview build.'
}
$server = Join-Path $dir.FullName 'plantree-workspace-server.exe'
if (!(Test-Path -LiteralPath $server)) { throw 'Missing workspace service executable.' }
$dataName = if ($CanvasPerformance -or $CanvasDrag) { 'v3-p74-server' } else { 'v3-workspace-server' }
$work = Join-Path (Join-Path $root '.ccs-temp') $dataName
New-Item -ItemType Directory -Path $work -Force | Out-Null
$keys = @('ADMIN_USERNAME','ADMIN_PASSWORD','JWT_SECRET','SMTP_HOST','SMTP_PORT','SMTP_FROM','SMTP_FROM_NAME','SMTP_USERNAME','SMTP_PASSWORD','SMTP_TLS_MODE','TLS_CERT_FILE','TLS_KEY_FILE','TRUSTED_PROXY_CIDRS','PLANTREE_INSECURE_HTTP','PORT','DATA_DIR','BIND_HOST','ALLOW_REGISTRATION','REQUIRE_EMAIL_VERIFICATION')
$old = @{}
foreach ($key in $keys) { $old[$key] = [Environment]::GetEnvironmentVariable($key) }
Push-Location -LiteralPath $work
try {
  foreach ($key in $keys) { [Environment]::SetEnvironmentVariable($key,$null) }
  $env:BIND_HOST = '127.0.0.1'
  $env:PORT = '18105'
  $env:ALLOW_REGISTRATION = 'true'
  $env:REQUIRE_EMAIL_VERIFICATION = 'false'
  $env:DATA_DIR = $work
  $phase = if ($CanvasDrag) { 'P7.5' } elseif ($CanvasPerformance) { 'P7.4' } elseif ($CanvasNavigation) { 'P7.3' } elseif ($CanvasTools) { 'P7.2' } elseif ($Canvas) { 'P7.1' } elseif ($Editor) { 'P6' } else { 'P5' }
  Write-Host "PlanTree $phase local test server at http://127.0.0.1:18105 (Ctrl+C to stop)"
  & $server
  if ($LASTEXITCODE) { throw "$phase server exited with code $LASTEXITCODE" }
} finally {
  foreach ($key in $keys) { [Environment]::SetEnvironmentVariable($key,$old[$key]) }
  Pop-Location
}
