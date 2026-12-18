[CmdletBinding()]
param(
  [ValidateSet('Windows','Android','Both')][string]$Platform = 'Both',
  [switch]$Offline,
  [switch]$Fresh,
  [switch]$Local,
  [switch]$History,
  [switch]$Sync,
  [switch]$Workspace,
  [switch]$Editor,
  [switch]$Canvas,
  [switch]$CanvasTools,
  [switch]$CanvasNavigation,
  [switch]$CanvasPerformance,
  [switch]$CanvasDrag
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
if (@($Local,$History,$Sync,$Workspace,$Editor,$Canvas,$CanvasTools,$CanvasNavigation,$CanvasPerformance,$CanvasDrag | Where-Object { $_.IsPresent }).Count -gt 1) { throw 'Choose only one preview' }
# P7.5 keeps P7.4's isolated data and uses separate artifact names.
if ($Editor -or $Canvas -or $CanvasTools -or $CanvasNavigation -or $CanvasPerformance -or $CanvasDrag) { $Workspace = $true }
if ($Sync -and $Platform -ne 'Windows') { throw 'Use -Sync -Platform Windows for the two-device lab' }
$entrypoint = if ($Local -or $History) { 'lib/main_v3_local.dart' } else { 'lib/main_v3_preview.dart' }
$appSuffix = if ($History) { '.preview.v3.history' } elseif ($Local) { '.preview.v3.local' } else { '.preview.v3' }
$label = if ($History) { 'PlanTree V3 History' } elseif ($Local) { 'PlanTree V3 Local' } else { 'PlanTree V3' }
$linkName = if ($History) { 'PlanTree-V3-History.lnk' } elseif ($Local) { 'PlanTree-V3-Local.lnk' } else { 'PlanTree-V3-Demo.lnk' }
$apkName = if ($History) { 'PlanTree-v3-p3-preview.apk' } elseif ($Local) { 'PlanTree-v3-p2-preview.apk' } else { 'PlanTree-v3-p1-preview.apk' }

if ($Sync) {
  $entrypoint = 'lib/main_v3_sync.dart'
  $linkName = 'PlanTree-P4-Sync.lnk'
}

if ($Workspace) {
  $entrypoint = 'lib/main.dart'
  $appSuffix = '.preview.v3.workspace'
  $phase = if ($Editor) { 'P6' } else { 'P5' }
  $label = if ($Editor) { 'PlanTree V3 Editor' } else { 'PlanTree V3 Workspace' }
  $linkName = if ($Editor) { 'PlanTree-P6-Editor.lnk' } else { 'PlanTree-P5-Workspace.lnk' }
  $apkName = if ($Editor) { 'PlanTree-v3-p6-preview.apk' } else { 'PlanTree-v3-p5-preview.apk' }
  if ($Canvas) {
    $phase = 'P7.1'
    $label = 'PlanTree V3 Canvas'
    $linkName = 'PlanTree-P7.1-Canvas.lnk'
    $apkName = 'PlanTree-v3-p7.1-preview.apk'
  } elseif ($CanvasPerformance -or $CanvasDrag) {
    $phase = if ($CanvasDrag) { 'P7.5' } else { 'P7.4' }
    $appSuffix = '.preview.v3.performance'
    $label = "PlanTree V3 $phase"
    $linkName = if ($CanvasDrag) { 'PlanTree-P7.5-EdgePan.lnk' } else { 'PlanTree-P7.4-Performance.lnk' }
    $apkName = if ($CanvasDrag) { 'PlanTree-v3-p7.5-preview.apk' } else { 'PlanTree-v3-p7.4-preview.apk' }
  } elseif ($CanvasTools -or $CanvasNavigation) {
    # Keep the Android label stable for the combined tools acceptance.
    $phase = if ($CanvasNavigation) { 'P7.3' } else { 'P7.2' }
    $label = 'PlanTree V3 Tools'
    $linkName = if ($CanvasNavigation) { 'PlanTree-P7.3-Navigation.lnk' } else { 'PlanTree-P7.2-Tools.lnk' }
    $apkName = if ($CanvasNavigation) { 'PlanTree-v3-p7.3-preview.apk' } else { 'PlanTree-v3-p7.2-preview.apk' }
  }
}

# Reuse Flutter/Gradle/CMake outputs only when the SDK, native project,
# dependencies and assets match. Dart edits (including adds/deletes) are
# incremental. The source snapshot and runnable artifacts stay per-run.
function Sync-WorkspaceCache {
  $inputs = Get-ChildItem -LiteralPath $snapshot -File -Force -Recurse
  $flutterBin = Split-Path -Parent (Get-Command flutter -CommandType Application | Select-Object -First 1).Source
  $sdkVersion = Join-Path $flutterBin 'cache\flutter.version.json'
  $identity = @($flutterBin)
  if (Test-Path -LiteralPath $sdkVersion) { $identity += (Get-FileHash -LiteralPath $sdkVersion).Hash }
  $hashes = @{}
  foreach ($file in ($inputs | Sort-Object FullName)) {
    $path = $file.FullName.Substring($snapshot.Length + 1)
    # Git may check out CRLF, while Flutter regenerates LF. Normalize just
    # the two generated copies so hashing and cache updates use identical bytes.
    if ($path -in 'windows\flutter\generated_plugin_registrant.cc','windows\flutter\generated_plugins.cmake') {
      $source = [IO.File]::ReadAllText($file.FullName)
      if ($source.Contains("`r`n")) {
        [IO.File]::WriteAllText($file.FullName,$source.Replace("`r`n","`n"),$utf8)
      }
    }
    $hashes[$path] = (Get-FileHash -LiteralPath $file.FullName).Hash
    if (!$path.StartsWith('lib\')) { $identity += "$path=$($hashes[$path])" }
  }
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    $digest = $sha.ComputeHash($utf8.GetBytes(($identity -join "`n")))
    $key = [BitConverter]::ToString($digest).Replace('-','').Substring(0,16)
  } finally { $sha.Dispose() }
  $cache = Join-Path $root ".ccs-temp\v3-cache\$key"
  $library = Join-Path $cache 'lib'
  if (Test-Path -LiteralPath (Join-Path $cache 'android\key.properties')) { throw 'Unexpected private build input in cache' }
  if (Test-Path -LiteralPath $library) {
    # Only remove stale, generated source copies in this cache's lib directory.
    foreach ($file in Get-ChildItem -LiteralPath $library -Recurse -File -Force) {
      $path = $file.FullName.Substring($cache.Length + 1)
      if (!$hashes.ContainsKey($path)) { Remove-Item -LiteralPath $file.FullName }
    }
  }
  foreach ($path in $hashes.Keys) {
    $dst = Join-Path $cache $path
    if ((Test-Path -LiteralPath $dst -PathType Leaf) -and (Get-FileHash -LiteralPath $dst).Hash -eq $hashes[$path]) { continue }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
    Copy-Item -LiteralPath (Join-Path $snapshot $path) -Destination $dst
    # A reverted source may predate the last successful incremental build.
    [IO.File]::SetLastWriteTimeUtc($dst,[DateTime]::UtcNow)
  }
  return $cache
}

# Stamp only the isolated snapshot, never the checkout or an open preview.
foreach ($entry in @('.metadata','analysis_options.yaml','pubspec.yaml','pubspec.lock','assets','lib')) {
  Copy-Item -LiteralPath (Join-Path $root $entry) -Destination $snapshot -Recurse
}
$native = @()
if ($win) { $native += 'windows' }
if ($apk) { $native += 'android' }
$files = git -C $root -c core.quotepath=false ls-files --cached --others --exclude-standard -- @native
if ($LASTEXITCODE) { throw 'Could not list native sources' }
foreach ($path in $files) {
  if ($path -match '(?i)(key\.properties|\.keystore|\.jks|local\.properties|\.env(?:\..*)?)$') { throw 'Unexpected private build input' }
  if (!(Test-Path -LiteralPath (Join-Path $root $path) -PathType Leaf)) { continue }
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
  # Earlier prototypes need just the picker. The workspace exercises local
  # sync and scheduled reminders, but never installs release updates.
  $doc = [Xml.XmlDocument]::new()
  $doc.PreserveWhitespace = $true
  $doc.Load($manifest)
  $androidNs = 'http://schemas.android.com/apk/res/android'
  $app = $doc.SelectSingleNode('/manifest/application')
  [void]$app.SetAttribute('label',$androidNs,$label)
  if (!$Workspace) { [void]$app.SetAttribute('usesCleartextTraffic',$androidNs,'false') }
  foreach ($node in @($doc.SelectNodes('/manifest/uses-permission | /manifest/application/receiver | /manifest/application/provider'))) {
    # PowerShell's XML adapter resolves .Name to the android:name attribute.
    if ($Workspace -and $node.LocalName -ne 'provider' -and $node.GetAttribute('name',$androidNs) -ne 'android.permission.REQUEST_INSTALL_PACKAGES') { continue }
    [void]$node.ParentNode.RemoveChild($node)
  }
  $doc.Save($manifest)
  foreach ($path in @('gradlew','gradlew.bat','gradle\wrapper\gradle-wrapper.jar')) {
    $src = Join-Path $root "android\$path"
    if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $snapshot "android\$path") }
  }
}

$buildLock = $null
Push-Location -LiteralPath $snapshot
try {
  $project = $snapshot
  if ($Workspace) {
    $lockPath = Join-Path $root '.ccs-temp\v3-previews\workspace.lock'
    $buildLock = [IO.File]::Open($lockPath,'OpenOrCreate','ReadWrite','None')
    if (!$Fresh) { $project = Sync-WorkspaceCache }
    Set-Location -LiteralPath $project
  }
  Write-Output "Build directory: $project"
  $pub = @('pub','get','--enforce-lockfile')
  if ($Offline) { $pub += '--offline' }
  & flutter @pub
  if ($LASTEXITCODE) { throw 'Unable to resolve locked dependencies' }
  $flags = @('--release','--no-pub',"--target=$entrypoint",'--dart-define=PLANTREE_ENV=dev')
  if ($Workspace) {
    $flags += @('--dart-define=PLANTREE_SERVER_URL=http://127.0.0.1:18105','--dart-define=PLANTREE_WORKSPACE_PREVIEW=true')
  }
  if ($win) {
    & flutter build windows @flags
    if ($LASTEXITCODE) { throw 'Windows preview failed' }
    $release = 'build\windows\x64\runner\Release'
    if ($project -ne $snapshot) {
      $runner = Join-Path $snapshot 'build\windows\x64\runner'
      New-Item -ItemType Directory -Path $runner -Force | Out-Null
      Copy-Item -LiteralPath (Join-Path $project $release) -Destination $runner -Recurse
    }
    $exe = Join-Path $snapshot "$release\plantree.exe"
    if (!(Test-Path -LiteralPath $exe)) { throw 'Missing preview executable' }
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut((Join-Path $root $linkName))
    $link.TargetPath = $exe
    $link.Arguments = if ($History) { '--dev-instance=v3-history' } elseif ($Local) { '--dev-instance=v3-local' } else { '--dev-instance=v3-planning' }
    $link.WorkingDirectory = Split-Path -Parent $exe
    $link.Description = if ($History) { 'PlanTree V3 - isolated planning history' } elseif ($Local) { 'PlanTree V3 - isolated local workspace' } else { 'PlanTree V3 - dual tree preview (memory only)' }
    if ($Workspace) {
      $profile = if ($CanvasPerformance -or $CanvasDrag) { 'v3-p74' } else { 'v3-workspace' }
      $link.Arguments = "--dev-instance=$profile"
      $link.Description = "PlanTree $phase - isolated workspace"
      $second = $shell.CreateShortcut((Join-Path $root ($linkName.Replace('.lnk','-B.lnk'))))
      $second.TargetPath = $exe
      $second.WorkingDirectory = $link.WorkingDirectory
      $second.Arguments = "--dev-instance=${profile}-b"
      $second.Description = "PlanTree $phase - second isolated workspace"
      $oldCgo = $env:CGO_ENABLED
      try {
        $env:CGO_ENABLED = '0'
        & go -C (Join-Path $root 'server') build -trimpath -o (Join-Path $snapshot 'plantree-workspace-server.exe') ./cmd/plantree-server
        if ($LASTEXITCODE) { throw 'Workspace service build failed' }
      } finally { $env:CGO_ENABLED = $oldCgo }
    }
    if ($Sync) {
      $folder = Split-Path -Parent $exe
      $launcher = Join-Path $folder 'start_planning_preview.ps1'
      Copy-Item -LiteralPath (Join-Path $root 'scripts\start_planning_preview.ps1') -Destination $launcher
      $oldCgo = $env:CGO_ENABLED
      try {
        $env:CGO_ENABLED = '0'
        & go -C (Join-Path $root 'server') build -trimpath -o (Join-Path $folder 'plantree-lab-server.exe') ./cmd/plantree-server
        if ($LASTEXITCODE) { throw 'Go preview build failed' }
      } finally { $env:CGO_ENABLED = $oldCgo }
      $link.TargetPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
      # WScript reinitializes the working directory when TargetPath changes.
      $link.WorkingDirectory = $folder
      $link.Arguments = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $launcher + '"'
      $link.WindowStyle = 7
      $link.Description = 'PlanTree P4 - two isolated devices and a local test service'
      $link.IconLocation = $exe + ',0'
    }
  }
  if ($apk) {
    $env:PLANTREE_ANDROID_PREVIEW_SIGNING = 'true'
    & flutter build apk @flags
    if ($LASTEXITCODE) { throw 'Android preview failed' }
    $apkPath = Join-Path $project 'build\app\outputs\flutter-apk\app-release.apk'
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
    if ($Workspace) {
      $forbidden = 'android\.permission\.REQUEST_INSTALL_PACKAGES'
      foreach ($permission in @('INTERNET','POST_NOTIFICATIONS','RECEIVE_BOOT_COMPLETED','SCHEDULE_EXACT_ALARM')) {
        if (!($badging -match "android\.permission\.$permission'")) { throw "Missing workspace permission: $permission" }
      }
    }
    if ($badging -match $forbidden) { throw 'Unexpected production permission in prototype' }
    Write-Output $badging[0]
    $out = Join-Path $root 'build\acceptance-apk'
    New-Item -ItemType Directory -Force -Path $out | Out-Null
    $target = Join-Path $out $apkName
    Copy-Item -LiteralPath $apkPath -Destination $target
    Get-FileHash -LiteralPath $target -Algorithm SHA256
  }
  # Change the shortcuts only after every requested build has passed.
  if ($win) {
    if ($Workspace) { $second.Save() }
    $link.Save()
    if ($Sync) {
      $saved = $shell.CreateShortcut((Join-Path $root $linkName))
      if ($saved.WorkingDirectory -ne $folder -or !$saved.Arguments.Contains($launcher)) {
        throw 'P4 shortcut does not refer to the built preview'
      }
    }
    Write-Output $exe
  }
} finally {
  if ($buildLock) { $buildLock.Dispose() }
  $env:PLANTREE_ANDROID_PREVIEW_SIGNING = $oldPreview
  Pop-Location
}
