[CmdletBinding()]
param(
  [ValidateSet('Windows','Android','Both')][string]$Platform = 'Both',
  [switch]$Offline,
  [switch]$Local,
  [switch]$History
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$run = [Guid]::NewGuid().ToString('N').Substring(0,12)
$snapshot = Join-Path $root ".ccs-temp\v3-previews\$run"
New-Item -ItemType Directory -Path $snapshot -Force | Out-Null
$win = $Platform -ne 'Android'
$apk = $Platform -ne 'Windows'
$utf8 = [Text.UTF8Encoding]::new($false)
$oldPreview = $env:PLANTREE_ANDROID_PREVIEW_SIGNING
if ($Local -and $History) { throw 'Choose only one preview' }
$entrypoint = if ($Local -or $History) { 'lib/main_v3_local.dart' } else { 'lib/main_v3_preview.dart' }
$appSuffix = if ($History) { '.preview.v3.history' } elseif ($Local) { '.preview.v3.local' } else { '.preview.v3' }
$label = if ($History) { 'PlanTree V3 History' } elseif ($Local) { 'PlanTree V3 Local' } else { 'PlanTree V3' }
$linkName = if ($History) { 'PlanTree-V3-History.lnk' } elseif ($Local) { 'PlanTree-V3-Local.lnk' } else { 'PlanTree-V3-Demo.lnk' }
$apkName = if ($History) { 'PlanTree-v3-p3-preview.apk' } elseif ($Local) { 'PlanTree-v3-p2-preview.apk' } else { 'PlanTree-v3-p1-preview.apk' }

# Use separate native build folders so an open V2 preview keeps its own DLLs,
# startup profile and application assets. Only copy project source.
foreach ($entry in @('.metadata','analysis_options.yaml','pubspec.yaml','pubspec.lock','assets','lib')) {
  Copy-Item -LiteralPath (Join-Path $root $entry) -Destination $snapshot -Recurse
}
$native = @()
if ($win) { $native += 'windows' }
if ($apk) { $native += 'android' }
$files = git -C $root -c core.quotepath=false ls-files -- @native
if ($LASTEXITCODE) { throw 'Could not list native sources' }
foreach ($path in $files) {
  if ($path -match '(?i)(key\.properties|\.keystore|\.jks|local\.properties)$') { throw 'Unexpected private build input' }
  $dst = Join-Path $snapshot $path
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
  Copy-Item -LiteralPath (Join-Path $root $path) -Destination $dst
}

if ($apk) {
  # Stamp the copy only. The V2 development, preview and production apps
  # can all coexist with this prototype, including on a physical device.
  $gradle = Join-Path $snapshot 'android\app\build.gradle.kts'
  $manifest = Join-Path $snapshot 'android\app\src\main\AndroidManifest.xml'
  $config = [IO.File]::ReadAllText($gradle)
  if (!$config.Contains('applicationIdSuffix = ".preview"')) { throw 'Preview variant missing' }
  [IO.File]::WriteAllText($gradle,$config.Replace('applicationIdSuffix = ".preview"', ('applicationIdSuffix = "' + $appSuffix + '"')),$utf8)
  # Only the Android system picker is needed. Do not carry the production
  # app's network, scheduled reminder, startup or APK installer capabilities.
  $doc = [Xml.XmlDocument]::new()
  $doc.PreserveWhitespace = $true
  $doc.Load($manifest)
  $androidNs = 'http://schemas.android.com/apk/res/android'
  $app = $doc.SelectSingleNode('/manifest/application')
  [void]$app.SetAttribute('label',$androidNs,$label)
  [void]$app.SetAttribute('usesCleartextTraffic',$androidNs,'false')
  foreach ($node in @($doc.SelectNodes('/manifest/uses-permission | /manifest/application/receiver | /manifest/application/provider'))) {
    [void]$node.ParentNode.RemoveChild($node)
  }
  $doc.Save($manifest)
  foreach ($path in @('gradlew','gradlew.bat','gradle\wrapper\gradle-wrapper.jar')) {
    $src = Join-Path $root "android\$path"
    if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $snapshot "android\$path") }
  }
}

Push-Location -LiteralPath $snapshot
try {
  $pub = @('pub','get','--enforce-lockfile')
  if ($Offline) { $pub += '--offline' }
  & flutter @pub
  if ($LASTEXITCODE) { throw 'Unable to resolve locked dependencies' }
  $flags = @('--release','--no-pub',"--target=$entrypoint",'--dart-define=PLANTREE_ENV=dev')
  if ($win) {
    & flutter build windows @flags
    if ($LASTEXITCODE) { throw 'Windows preview failed' }
    $exe = Join-Path $snapshot 'build\windows\x64\runner\Release\plantree.exe'
    if (!(Test-Path -LiteralPath $exe)) { throw 'Missing preview executable' }
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut((Join-Path $root $linkName))
    $link.TargetPath = $exe
    $link.Arguments = if ($History) { '--dev-instance=v3-history' } elseif ($Local) { '--dev-instance=v3-local' } else { '--dev-instance=v3-planning' }
    $link.WorkingDirectory = Split-Path -Parent $exe
    $link.Description = if ($History) { 'PlanTree V3 - isolated planning history' } elseif ($Local) { 'PlanTree V3 - isolated local workspace' } else { 'PlanTree V3 - dual tree preview (memory only)' }
    $link.Save()
    Write-Output $exe
  }
  if ($apk) {
    $env:PLANTREE_ANDROID_PREVIEW_SIGNING = 'true'
    & flutter build apk @flags
    if ($LASTEXITCODE) { throw 'Android preview failed' }
    $apkPath = Join-Path $snapshot 'build\app\outputs\flutter-apk\app-release.apk'
    $sdk = $env:ANDROID_HOME
    if (!$sdk) { $sdk = $env:ANDROID_SDK_ROOT }
    if (!$sdk) { $sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
    $tools = Join-Path $sdk 'build-tools\36.0.0'
    # Windows PowerShell 5 promotes Java stderr warnings to terminating errors
    # when the caller redirects output. Preserve the text and check the result.
    $signer = (Resolve-Path -LiteralPath (Join-Path $tools 'apksigner.bat')).Path
    $previous = $ErrorActionPreference
    try {
      $ErrorActionPreference = 'Continue'
      $verification = & $signer verify --verbose $apkPath 2>&1
      $verifyCode = $LASTEXITCODE
    } finally {
      $ErrorActionPreference = $previous
    }
    $verification | ForEach-Object { Write-Output $_.ToString() }
    if ($verifyCode -ne 0 -or !($verification -match '^Verifies$')) {
      throw 'Android preview signature verification failed'
    }
    $badging = & (Join-Path $tools 'aapt.exe') dump badging $apkPath
    if ($LASTEXITCODE -or !$badging[0].StartsWith("package: name='com.plantree.app$appSuffix'")) {
      throw 'Unexpected application identifier'
    }
    $forbidden = 'android\.permission\.(INTERNET|POST_NOTIFICATIONS|RECEIVE_BOOT_COMPLETED|SCHEDULE_EXACT_ALARM|REQUEST_INSTALL_PACKAGES)'
    if ($badging -match $forbidden) { throw 'Unexpected production permission in prototype' }
    Write-Output $badging[0]
    $out = Join-Path $root 'build\acceptance-apk'
    New-Item -ItemType Directory -Force -Path $out | Out-Null
    $target = Join-Path $out $apkName
    Copy-Item -LiteralPath $apkPath -Destination $target
    Get-FileHash -LiteralPath $target -Algorithm SHA256
  }
} finally {
  $env:PLANTREE_ANDROID_PREVIEW_SIGNING = $oldPreview
  Pop-Location
}
