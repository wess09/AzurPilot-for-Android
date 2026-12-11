# 更新日志 / Changelog

本项目遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/) 格式；
版本号见各 Release（`AzurPilot-Android-<version>`）。

This project follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
see each Release (`AzurPilot-Android-<version>`) for version numbers.

## Unreleased · 2026-10-02

### 新增 / Added

- **局域网控制**（设置 → Runtime，默认关闭）：开启并重启 Runtime 后，运行时 WebUI 绑定 0.0.0.0，同一 Wi-Fi 下的电脑可用浏览器直接控制挂机；首次使用自动生成访问口令，设置页可直接查看。
- **远程访问**（设置 → Runtime，默认关闭）：开启并重启 Runtime 后，经上游 localshare 中转生成可从公网访问的入口（P2P 直连优先，SSH 隧道兜底），出门也能用网页控制；开启时若未设访问口令会自动生成，请妥善保管。
- **重启 Runtime**（设置 → Runtime）：一键重启运行时进程，是上述开关改动的生效入口，也可用于会话卡死后的手动恢复；重启前会先让运行中的任务收尾，任务不会跨重启自动恢复。
- **本体热更走 Mirror 酱**：下载渠道选 Mirror 酱后，运行时自带的 AzurPilot 更新器改用它下载增量 Git Pack（稳定通道 master），未启用或 CDK 被拒时照常回退 Git。
- **国内源自动切换**：渠道为 CNB 或 Mirror 酱时，宿主自动把 `deploy.yaml` 的更新源写成上游哨兵 `git://git.pull/AzurPilot`（实际落到 CNB / GitCode），分支随渠道对齐，改完立即生效，无需重装运行时。

- **LAN control** (Settings → Runtime, off by default): after enabling and restarting the Runtime, the runtime WebUI binds 0.0.0.0 so computers on the same Wi-Fi can control the automation from a browser; the access password is generated on first use and shown on the settings page.
- **Remote access** (Settings → Runtime, off by default): after enabling and restarting the Runtime, a publicly reachable entry is created via the upstream localshare relay (P2P preferred, SSH tunnel fallback) so you can control it from the web anywhere; the access password is generated automatically if not set — keep it safe.
- **Restart Runtime** (Settings → Runtime): one-tap restart of the runtime process; it applies the toggles above and recovers a wedged session. Running tasks are wound down first and do not resume across the restart.
- **MirrorChyan for the runtime itself**: with the MirrorChyan channel selected, the runtime's own AzurPilot updater pulls incremental Git packs from MirrorChyan (stable/master line) and falls back to plain Git when the channel is off or the CDK is rejected.
- **Automatic domestic source switching**: for CNB or MirrorChyan the host writes upstream's `git://git.pull/AzurPilot` sentinel (resolved to CNB / GitCode) into `deploy.yaml` and aligns the branch with the channel; changes apply immediately without reinstalling the runtime.

### 变更 / Changed

- **更新检查统一 10 分钟**：宿主版本、运行环境与增量更新改为每 10 分钟自动检查一次，不再按固定时刻每天检查，设置里的「检查时间」一并移除；「自动检查更新」开关移到运行环境页，原「更新与镜像」页改名为「软件更新」。
- **Ten-minute update cadence**: host, runtime, and incremental updates are now checked every ten minutes instead of once a day at a chosen hour, the "check time" picker is gone, and the auto-check toggle moved to the runtime page (renamed from "Updates & mirrors" to "Software updates").
- **基座换成 Debian 13**：Runtime 由 Ubuntu 24.04 改为 Debian 13（trixie）slim，按镜像层摘要下载并校验，构建不再受滚动 tag 影响；apt 清单与运行时布局保持不变。
- **Base switched to Debian 13**: the runtime now builds on Debian 13 (trixie) slim, fetched and verified by image-layer digest so a moving tag cannot change the base; the apt package set and runtime layout stay the same.
- **本体跟随上游 master**：Runtime 镜像改为从 AzurPilot `master` 分支构建，与本体的 Mirror 酱 Git Pack 通道同一条线，dev / master 混用不会再让已安装版本前后跳动。
- **Runtime tracks upstream master**: images are now built from AzurPilot `master`, the same line MirrorChyan publishes packs from, so mixing dev and master can no longer flap the installed version.
- **热更统一走公共 WS 更新器**：删除旧的预构建前端 dist 下载与私有 `android_update` overlay，增量热更改由运行时公共 WebSocket `updater.status / apply` 驱动，前端继续用内置 Node.js 本地编译。
- **Unified WebSocket updater for hot updates**: removed the legacy prebuilt-frontend dist download and the private `android_update` overlay; incremental hot updates now run through the runtime's public WebSocket `updater.status / apply`, while the frontend keeps building locally with the bundled Node.js.

### 修复 / Fixed

- 虚拟屏游戏画面内的横划不再切换配置页；周围留白和控制区仍可正常翻页。
- Horizontal drags inside the virtual-display game frame no longer switch tabs; margins and controls retain normal page gestures.

- 逐页整理设置界面：信息行标签不再被挤成多行，后台保活的机制名不再夹杂英文类名并改称「七路保活机制」（与列表一致），移除「应用锁屏保护」「开源组件」两处重复标题。
- 修复 proot 环境缺少宿主 uid 的 `/etc/passwd` 条目导致 ssh 无法启动的问题（远程访问在 Android 上运行的前提）。
- `android_host.py` 边界 overlay 改为随 APK 分发并在每次拉起会话前同步进 rootfs：只走热更的用户也能拿到 overlay 更新。
- 构建期校验上游更新服务装配点（公共 WS `updater.*` 与 Mirror 酱客户端）：上游改名时构建直接失败，不再静默退回 Git 通道。
- `tools/flutter-android.ps1` 自动探测 JDK 与仓库内 SDK，新增 `-Provision`（装 emulator 与系统镜像并建 AVD）、`-Emulator`（复用或拉起模拟器）、`-NoAttach`（只安装启动）；多台设备在线不再直接报错，原生命令写到 stderr 的警告也不会再中断构建。

- Settings pages tidied page by page: info-row labels no longer wrap into multiple lines, the keep-alive mechanism names drop the English class names and now read "seven keep-alive mechanisms" consistent with the list, and the duplicated "App lock" / "Open-source components" section titles are removed.
- Fixed ssh failing to start because the proot environment lacked an `/etc/passwd` entry for the host app's uid (a prerequisite for remote access on Android).
- The `android_host.py` boundary overlay is now shipped with the APK and synced into the rootfs before every session spawn, so hot-update-only users also receive overlay updates.
- The build now verifies the upstream update-method contract (MirrorChyan client, domestic-source sentinel, hot-update seams); a rename fails the build instead of silently degrading to Git.
- `tools/flutter-android.ps1` now discovers the JDK and in-repo SDK, adds `-Provision` (emulator + system image + AVD), `-Emulator` (reuse or boot an emulator), and `-NoAttach` (install and launch only); multiple attached devices no longer abort, and warnings written to stderr no longer kill the Gradle build.
