<#
准备唯一 Flutter 工程，随后连接真实 Android 进行热重载。
Prepares the sole Flutter project and attaches hot reload to the actual Android app.
#>
[CmdletBinding()]
param([switch]$PrepareOnly, [switch]$NoBuild, [switch]$NoWatch, [string]$Serial, [string]$Adb)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$sdk = if ($env:FLUTTER_ROOT) { $env:FLUTTER_ROOT } else { Join-Path $repo 'tools/.cache/flutter-sdk' }
if (!(Test-Path -LiteralPath (Join-Path $sdk 'bin/flutter.bat'))) {
    New-Item -ItemType Directory -Force (Split-Path -Parent $sdk) | Out-Null
    & git clone --depth 1 --branch 3.50.2 https://github.com/flutter/flutter.git $sdk
    if ($LASTEXITCODE -ne 0) { throw 'Flutter checkout failed' }
}
$env:FLUTTER_ROOT = $sdk
Push-Location (Join-Path $repo 'src/ui')
try {
    & (Join-Path $sdk 'bin/flutter.bat') pub get
    if ($LASTEXITCODE -ne 0) { throw 'Flutter dependency resolution failed' }
} finally { Pop-Location }
if ($PrepareOnly) { return }
& (Join-Path $PSScriptRoot 'flutter-android.ps1') -Serial $Serial -Adb $Adb -NoBuild:$NoBuild -NoWatch:$NoWatch
