<#
构建并运行真实 Android 宿主，附着 Flutter 热重载；不使用模拟数据。

Builds and runs the real Android host and attaches Flutter hot reload without simulated data.
#>
[CmdletBinding()]
param(
    [string]$Serial,
    [string]$Adb,
    [switch]$NoBuild,
    [switch]$NoWatch,
    [string]$GradleInitScript
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
& (Join-Path $PSScriptRoot 'flutter-dev.ps1') -PrepareOnly
if (!$env:FLUTTER_ROOT) { $env:FLUTTER_ROOT = Join-Path $repo 'tools/.cache/flutter-sdk' }
if (!$env:ANDROID_HOME -and (Test-Path (Join-Path $repo 'tools/.cache/android-sdk'))) {
    $env:ANDROID_HOME = Join-Path $repo 'tools/.cache/android-sdk'
}
if (!$env:JAVA_HOME -and (Test-Path (Join-Path $repo 'tools/.cache/flutter-migration/jdk'))) {
    $env:JAVA_HOME = (Get-ChildItem (Join-Path $repo 'tools/.cache/flutter-migration/jdk') -Directory | Select-Object -First 1).FullName
}
if (!$Adb) {
    $found = Get-Command adb -ErrorAction SilentlyContinue
    if ($found) { $Adb = $found.Source }
    elseif ($env:ANDROID_HOME) { $Adb = Join-Path $env:ANDROID_HOME 'platform-tools/adb.exe' }
}
if (!$Adb -or !(Test-Path -LiteralPath $Adb)) { throw 'Specify -Adb or configure ANDROID_HOME' }
if (!$Serial) {
    $devices = @(& $Adb devices | Select-String '^([^\s]+)\s+device$' | ForEach-Object { $_.Matches[0].Groups[1].Value })
    if ($devices.Count -ne 1) { throw 'Connect one device or specify -Serial' }
    $Serial = $devices[0]
}
if (!$NoBuild) {
    $abi = (& $Adb -s $Serial shell getprop ro.product.cpu.abi).Trim()
    if ($abi -notin @('arm64-v8a', 'x86_64')) { throw "Unsupported ABI: $abi" }
    $buildArgs = @('-p', (Join-Path $repo 'tools/build/android'), 'assembleDebug', "-Pazurpilot.releaseAbi=$abi", '--console=plain')
    if ($GradleInitScript) { $buildArgs += @('--init-script', (Resolve-Path -LiteralPath $GradleInitScript).Path) }
    & (Join-Path $repo 'tools/build/android/gradlew.bat') @buildArgs
    if ($LASTEXITCODE -ne 0) { throw 'Android build failed' }
    $apk = Get-ChildItem (Join-Path $repo 'tools/build/android/app/build/outputs/apk/debug') -Filter '*.apk' | Select-Object -First 1
    if (!$apk) { throw 'Debug APK not found' }
    & $Adb -s $Serial install -r $apk.FullName
    if ($LASTEXITCODE -ne 0) { throw 'APK install failed; existing app data was not removed' }
}
& $Adb -s $Serial shell am start -n com.azurpilot.ghio/com.azurpilot.ghio.MainActivity
if ($LASTEXITCODE -ne 0) { throw 'Android launch failed' }
Push-Location (Join-Path $repo 'src/ui')
try {
    if ($NoWatch) {
        & (Join-Path $env:FLUTTER_ROOT 'bin/flutter.bat') attach -d $Serial --app-id com.azurpilot.ghio
    } else {
        & (Join-Path $PSScriptRoot 'flutter-session.ps1') -Sdk $env:FLUTTER_ROOT -Workdir (Get-Location).Path -FlutterArguments @('attach', '-d', $Serial, '--app-id', 'com.azurpilot.ghio')
    }
} finally { Pop-Location }
