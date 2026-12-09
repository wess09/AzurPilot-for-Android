<#
构建并运行真实 Android 宿主，附着 Flutter 热重载；不使用模拟数据。
没有连接设备时可用 -Emulator 自动拉起 AVD 并等到开机完成，-Provision 会先装好
emulator 与系统镜像并创建 AVD。

Builds and runs the real Android host with Flutter hot reload. Without a connected
device, -Emulator boots an AVD and waits until Android finishes booting, while
-Provision installs the emulator packages and creates the AVD first.
#>
[CmdletBinding()]
param(
    [string]$Serial,
    [string]$Adb,
    [switch]$NoBuild,
    [switch]$NoWatch,
    [string]$GradleInitScript,
    [switch]$Emulator,
    [string]$Avd,
    [switch]$Provision,
    [switch]$Headless,
    [switch]$NoAttach,
    [int]$BootTimeoutSeconds = 300
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$defaultAvdName = 'azurpilot-api36'
$systemImageApi = 36

function Invoke-Native {
    # 原生命令常把进度/警告写到 stderr，PS 5.1 会把它当成错误记录并因 Stop 偏好直接中断；
    # 这里只按退出码判定成败，输出照原样打印。
    # Native tools write progress and warnings to stderr, which PS 5.1 turns into error
    # records and aborts under a Stop preference; judge the result by exit code instead.
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(ValueFromRemainingArguments)][string[]]$Arguments
    )
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $FilePath @Arguments 2>&1 | ForEach-Object { Write-Host $_ }
        return $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
}

function Resolve-AndroidSdk {
    # 优先环境变量，其次仓库内自带的 SDK 缓存，保证脚本在无全局配置的机器上也能跑。
    # Environment first, then the in-repo SDK cache so a bare machine still works.
    foreach ($candidate in @($env:ANDROID_HOME, (Join-Path $repo 'tools/.cache/android-sdk'))) {
        if ($candidate -and (Test-Path (Join-Path $candidate 'platform-tools'))) { return $candidate }
    }
    throw '未找到 Android SDK：请设置 ANDROID_HOME 或准备 tools/.cache/android-sdk'
}

function Resolve-JdkHome {
    # Gradle 与 cmdline-tools 都需要 JDK；先认 JAVA_HOME，再按仓库基线（17）优先探测常见厂商目录。
    # Gradle and cmdline-tools both need a JDK: honour JAVA_HOME, then probe vendor folders
    # with the repo's Java 17 baseline first.
    $direct = @(
        $env:JAVA_HOME,
        (Join-Path $repo 'tools/.cache/java'),
        (Join-Path $env:LOCALAPPDATA 'Programs/Android Studio/jbr'),
        'C:\Program Files\Android\Android Studio\jbr'
    )
    foreach ($candidate in $direct) {
        if (!$candidate) { continue }
        if (Test-Path (Join-Path $candidate 'bin/java.exe')) { return $candidate }
        if (Test-Path $candidate) {
            $nested = Get-ChildItem $candidate -Directory -ErrorAction SilentlyContinue |
                Where-Object { Test-Path (Join-Path $_.FullName 'bin/java.exe') } |
                Select-Object -First 1
            if ($nested) { return $nested.FullName }
        }
    }
    $vendors = @(
        'C:\Program Files\Eclipse Adoptium',
        'C:\Program Files\Java',
        'C:\Program Files\Zulu',
        'C:\Program Files\Microsoft',
        'C:\Program Files\BellSoft'
    )
    $candidates = foreach ($vendor in $vendors) {
        if (!(Test-Path $vendor)) { continue }
        Get-ChildItem $vendor -Directory -ErrorAction SilentlyContinue |
            Where-Object { Test-Path (Join-Path $_.FullName 'bin/java.exe') }
    }
    # 17 优先，其次 21，再到其余版本；避免默认挑到 25 这类尚未验证的组合。
    # Prefer 17, then 21, then anything else instead of picking an unverified 25 first.
    return @($candidates |
        Sort-Object @{ Expression = { if ($_.Name -match '17') { 0 } elseif ($_.Name -match '21') { 1 } else { 2 } } },
                    @{ Expression = { $_.Name } } |
        Select-Object -First 1 -ExpandProperty FullName)
}

function Get-DeviceSerials {
    @(& $script:AdbPath devices |
        Select-String '^([^\s]+)\s+device$' |
        ForEach-Object { $_.Matches[0].Groups[1].Value })
}

function Get-AvdNames {
    $emulatorExe = Join-Path $script:SdkRoot 'emulator/emulator.exe'
    if (!(Test-Path $emulatorExe)) { return @() }
    @(& $emulatorExe -list-avds 2>$null |
        Where-Object { $_ -and $_ -notmatch '^\s*(INFO|WARNING|ERROR)' } |
        ForEach-Object { $_.Trim() })
}

function Install-EmulatorPackages {
    # sdkmanager / avdmanager 都是 Java 工具，必须先有 JAVA_HOME，否则只会报一句泛化错误。
    # Both tools are Java-based, so JAVA_HOME must exist before anything is installed.
    $sdkmanager = Join-Path $script:SdkRoot 'cmdline-tools/latest/bin/sdkmanager.bat'
    $avdmanager = Join-Path $script:SdkRoot 'cmdline-tools/latest/bin/avdmanager.bat'
    if (!(Test-Path $sdkmanager) -or !(Test-Path $avdmanager)) {
        throw '缺少 cmdline-tools：请在 SDK 中安装 cmdline-tools;latest'
    }
    $image = "system-images;android-$systemImageApi;google_apis;$script:HostAbiTag"
    Write-Host "Provision: emulator + $image"
    if ((Invoke-Native $sdkmanager "--sdk_root=$script:SdkRoot" 'emulator' 'platform-tools' $image) -ne 0) {
        throw 'sdkmanager 安装 emulator / 系统镜像失败'
    }
    if (@(Get-AvdNames) -contains $defaultAvdName) { return }
    if ((Invoke-Native $avdmanager 'create' 'avd' '--force' '--name' $defaultAvdName '--package' $image '--device' 'pixel_6') -ne 0) {
        throw "创建 AVD $defaultAvdName 失败"
    }
}

function Start-EmulatorDevice {
    param([string]$Name)
    $emulatorExe = Join-Path $script:SdkRoot 'emulator/emulator.exe'
    if (!(Test-Path $emulatorExe)) {
        throw '未安装 emulator：先运行 flutter-android.ps1 -Provision'
    }
    if ((Get-AvdNames) -notcontains $Name) {
        throw "AVD $Name 不存在：先运行本脚本 -Provision，或用 -Avd 指定已有 AVD"
    }
    $before = @(Get-DeviceSerials)
    $arguments = @('-avd', $Name, '-no-boot-anim', '-no-snapshot-save', '-netdelay', 'none', '-netspeed', 'full')
    if ($Headless) { $arguments += @('-no-window', '-gpu', 'swiftshader_indirect') }
    Write-Host "启动模拟器 $Name（首次冷启动可能较慢）"
    Start-Process -FilePath $emulatorExe -ArgumentList $arguments | Out-Null
    $deadline = (Get-Date).AddSeconds($BootTimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 3
        $started = @(Get-DeviceSerials | Where-Object { $before -notcontains $_ })
        if ($started.Count -lt 1) { continue }
        $target = $started[0]
        & $script:AdbPath -s $target wait-for-device 2>$null | Out-Null
        $booted = (& $script:AdbPath -s $target shell getprop sys.boot_completed 2>$null).Trim()
        if ($booted -eq '1') {
            Write-Host "模拟器就绪：$target"
            return $target
        }
    }
    throw "模拟器 $Name 在 $BootTimeoutSeconds 秒内未完成启动；可加大 -BootTimeoutSeconds 或检查 Hyper-V/WHPX 加速"
}

& (Join-Path $PSScriptRoot 'flutter-dev.ps1') -PrepareOnly
if (!$env:FLUTTER_ROOT) { $env:FLUTTER_ROOT = Join-Path $repo 'tools/.cache/flutter-sdk' }

$script:SdkRoot = Resolve-AndroidSdk
$env:ANDROID_HOME = $script:SdkRoot
$env:ANDROID_SDK_ROOT = $script:SdkRoot
$script:HostAbiTag = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'arm64-v8a' } else { 'x86_64' }

if (!$Adb) { $Adb = Join-Path $script:SdkRoot 'platform-tools/adb.exe' }
if (!(Test-Path -LiteralPath $Adb)) { throw 'Specify -Adb or configure ANDROID_HOME' }
$script:AdbPath = $Adb

if ($Provision) { Install-EmulatorPackages }

$jdk = Resolve-JdkHome
if ($jdk) {
    $env:JAVA_HOME = $jdk
    Write-Host "JDK: $jdk"
} elseif (!$NoBuild -or $Provision) {
    # 构建走 Gradle，-Provision 走 sdkmanager，两者都依赖 JDK。
    # Gradle builds and sdkmanager provisioning both need a JDK.
    throw '未找到 JDK 17：可执行 winget install EclipseAdoptium.Temurin.17.JDK，或设置 JAVA_HOME / 安装 Android Studio'
}

if (!$Serial) {
    $devices = @(Get-DeviceSerials)
    # 模拟器串口形如 emulator-5554；MuMu、夜神之类走 TCP，形如 127.0.0.1:7555。
    # Emulator serials look like emulator-5554, while MuMu/NoxPlayer use TCP such as 127.0.0.1:7555.
    $runningEmulators = @($devices |
        Where-Object { $_ -match '^emulator-' -or $_ -match '^127\.0\.0\.1:' } |
        Sort-Object @{ Expression = { if ($_ -match '^emulator-') { 0 } else { 1 } } })
    if ($Avd -or $Provision -or ($Emulator -and $runningEmulators.Count -eq 0)) {
        $avdName = if ($Avd) { $Avd } else { $defaultAvdName }
        $Serial = Start-EmulatorDevice $avdName
    } elseif ($Emulator -and $runningEmulators.Count -ge 1) {
        $Serial = $runningEmulators[0]
        Write-Host "复用已运行的模拟器：$Serial"
    } elseif ($devices.Count -eq 1) {
        $Serial = $devices[0]
        Write-Host "使用已连接设备：$Serial"
    } elseif ($devices.Count -gt 1) {
        throw ("连接了多台设备：" + ($devices -join '、') + '；用 -Serial 指定，或加 -Emulator 复用模拟器')
    } else {
        throw '没有连接设备：接上一台设备，或加 -Emulator 自动拉起模拟器（首次先 -Provision）'
    }
}

if (!$NoBuild) {
    $abi = (& $script:AdbPath -s $Serial shell getprop ro.product.cpu.abi).Trim()
    if ($abi -notin @('arm64-v8a', 'x86_64')) { throw "Unsupported ABI: $abi" }
    $buildArgs = @('-p', (Join-Path $repo 'tools/build/android'), 'assembleDebug', "-Pazurpilot.releaseAbi=$abi", '--console=plain')
    if ($GradleInitScript) { $buildArgs += @('--init-script', (Resolve-Path -LiteralPath $GradleInitScript).Path) }
    if ((Invoke-Native (Join-Path $repo 'tools/build/android/gradlew.bat') @buildArgs) -ne 0) {
        throw 'Android build failed'
    }
    $apk = Get-ChildItem (Join-Path $repo 'tools/build/android/app/build/outputs/apk/debug') -Filter '*.apk' | Select-Object -First 1
    if (!$apk) { throw 'Debug APK not found' }
    if ((Invoke-Native $script:AdbPath '-s' $Serial 'install' '-r' $apk.FullName) -ne 0) {
        throw 'APK install failed; existing app data was not removed'
    }
}
if ((Invoke-Native $script:AdbPath '-s' $Serial 'shell' 'am' 'start' '-n' 'com.azurpilot.ghio/com.azurpilot.ghio.MainActivity') -ne 0) {
    throw 'Android launch failed'
}
if ($NoAttach) {
    Write-Host "已安装并启动：$Serial"
    return
}
Push-Location (Join-Path $repo 'src/ui')
try {
    if ($NoWatch) {
        & (Join-Path $env:FLUTTER_ROOT 'bin/flutter.bat') attach -d $Serial --app-id com.azurpilot.ghio
    } else {
        & (Join-Path $PSScriptRoot 'flutter-session.ps1') -Sdk $env:FLUTTER_ROOT -Workdir (Get-Location).Path -FlutterArguments @('attach', '-d', $Serial, '--app-id', 'com.azurpilot.ghio')
    }
} finally { Pop-Location }
