# Android 模块说明

`app/` 是 Android 宿主 Gradle 工程根目录。产品概览见仓库根 [README.md](../README.md)；维护者应从 [开发指南](../doc/development-guide.md)、[模块参考](../doc/module-reference.md) 与 [文档索引](../doc/README.md) 开始。会话交接记录位于 [`handoff/`](../handoff/)。

## 责任范围

本模块包含 Kotlin/Compose 宿主、特权进程接口、native bridge、PRoot 库打包与构建逻辑。应用支持 Material 3 与 Miuix 两种界面风格，实际选择由 `UiStyle` 设置决定；不要将任一风格视为唯一 UI 实现。

构建与验证命令、Runtime 产物前置条件、签名规则以及本地 Windows 注意事项以 [开发指南](../doc/development-guide.md) 为准。PI 打包配置见 [构建 Profile](../doc/build-profiles.md)，特权回环桥的 framing 和端点契约见 [特权桥协议](../doc/privileged-bridge-protocol.md)。

## Module overview

`app/` is the Gradle root for the Android host project. Read the repository [README.md](../README.md) for the product overview; maintainers should begin with the [development guide](../doc/development-guide.md), [module reference](../doc/module-reference.md), and [documentation index](../doc/README.md). Session handoff notes live in [`handoff/`](../handoff/).

## Ownership

This module contains the Kotlin/Compose host, privileged-process interfaces, native bridge, PRoot-library packaging, and build logic. The app supports both Material 3 and Miuix UI styles; the `UiStyle` setting selects the active style, so neither style is the sole UI implementation.

Use the [development guide](../doc/development-guide.md) for build and validation commands, Runtime-artifact prerequisites, signing rules, and Windows-local notes. See [build profiles](../doc/build-profiles.md) for PI packaging configuration and the [privileged bridge protocol](../doc/privileged-bridge-protocol.md) for loopback framing and endpoint contracts.

## 本地模拟器测试

`tools/flutter-android.ps1` 串联「构建 → 安装 → 启动 → 热重载」，并自动探测 JDK（`JAVA_HOME`、
仓库缓存、Adoptium / Zulu / Microsoft 等常见安装目录，优先 17）与仓库内自带 SDK
（`tools/.cache/android-sdk`），不必先配好全局环境变量。

```powershell
# 首次：安装 emulator 与系统镜像并创建 AVD（数 GB 下载，需要 JDK）
./tools/flutter-android.ps1 -Provision

# 日常：复用已运行的模拟器；没有则拉起 AVD，构建安装后挂上热重载
./tools/flutter-android.ps1 -Emulator

# 自动化：只构建、安装、启动，不进入热重载会话
./tools/flutter-android.ps1 -Emulator -NoAttach
```

多台设备同时在线用 `-Serial` 指定；`-Emulator` 优先复用标准 AVD（`emulator-5554` 之类），
其次才挑 MuMu / 夜神这类 `127.0.0.1:7555` 的 TCP 设备。`-Headless` 无窗口运行，
`-BootTimeoutSeconds` 调整冷启动等待上限；没有硬件加速（Hyper-V / WHPX）时冷启动会明显变慢。

## Local emulator testing

`tools/flutter-android.ps1` runs build → install → launch → hot reload and resolves the JDK
(`JAVA_HOME`, the in-repo cache, or the usual Adoptium / Zulu / Microsoft install folders,
preferring 17) plus the in-repo SDK cache (`tools/.cache/android-sdk`), so no global
environment setup is required.

```powershell
./tools/flutter-android.ps1 -Provision          # once: emulator, system image, AVD
./tools/flutter-android.ps1 -Emulator           # reuse or boot an AVD, then hot reload
./tools/flutter-android.ps1 -Emulator -NoAttach # build, install, launch only
```

Pass `-Serial` when several devices are attached. `-Emulator` prefers a standard AVD
(`emulator-5554`-style) over MuMu/NoxPlayer TCP devices (`127.0.0.1:7555`). Use
`-Headless` for windowless runs and `-BootTimeoutSeconds` when cold boot is slow without
Hyper-V / WHPX acceleration.
