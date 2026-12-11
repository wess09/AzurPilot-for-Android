# 重构功能差距

基准是本地 Git `6e3a78c`。旧版本有实现不等于旧版本经过实机验证；本表比较实际代码入口和当前验证记录。
本次重构尚未完成。不得把已编译、模拟协议测试通过或 GUI 按钮存在写成整项功能可用。

| 能力 | 当前状态 | 还需要完成 |
| --- | --- | --- |
| 本机 PRoot 安装、启动、停止、重启 | 干净镜像模拟器集成测试通过 | ARM64 实机回归 |
| 轻量 APK 首次下载 Runtime | 已补接发布清单、下载、校验和安装 | 当前正式发布镜像仍需新架构兼容验收 |
| 更新源与 ABI 选择 | 已补 GitHub/CNB/Mirror 酱选择、本 ABI 轻量 APK 与渠道自动同步到 deploy.yaml | 任意自定义源与各渠道实机验收 |
| Runtime 整包更新 | 已实现下载、校验与回滚 | 管理事务、真实新旧包升级仍需验证 |
| Runtime 源码热更新 | 已接回手动检查、进度展示与空闲自动热更新；统一走公共 WS `updater.*`，本体走 Mirror 酱 Git Pack（master 通道）并保留 Git 回退，本地更新事务回归通过 | Android 实机升级与重启联调 |
| APK 自更新 | 下载与签名验证已有代码 | 系统安装权限、覆盖升级和重启恢复验证 |
| 后台运行 | 已补前台服务 CPU 唤醒锁 | 旧版完整保活、进程被杀及设备重启恢复尚未恢复 |
| AP WS、配置持久化、日志 | 真实 Runtime 集成测试通过 | 导入导出、工具任务、统计等旧功能尚未完整接回 |
| 虚拟屏截图、输入、滑动 | 模拟器设备测试通过 | 新镜像中的游戏完整运行、前后台切换回归 |
| 主屏无障碍 | 没有完整接到 AP Python，截图仍有黑屏问题 | AP 设备协议、前台游戏约束与真实截图/触控链路 |
| 实时画面与手动接管 | Flutter 平台纹理接线已有，设备页目前主要使用截图 | 连续画面、完整触控序列、生命周期回归 |
| MNN OCR | 六模型、独立进程与 AP Python 调用实测通过 | ARM64 实机及运行中长时间稳定性验证 |
| 内置 ADB、Shizuku、Root | 基础代码保留、授权入口接入 | 三条授权路径分别完成真实设备验证 |
| 公网远程 | 已接回公网 IP 直连、WebRTC P2P 和 Cloudflare 隧道兜底；本地协议测试通过 | 公网双设备联调 |
| 二维码授权管理 | 标准 QR 与 AP 配对 API 已接入 | 相机、领取、撤销、重连完整设备联调 |
| 悬浮控制与屏保 | 旧实现已删除，尚未重写 | Flutter GUI 与 Core 命令重接 |
| 桌面小组件与快捷控制 | 缺失 | 平台入口接入 Core，状态与命令验收 |
| 宿主日志、快照及诊断导出 | Runtime 文件日志保留，完整诊断流程缺失 | 宿主日志归档、清理和可分享的诊断包 |
| 设备分辨率及渠道 SDK 弹窗处理 | 虚拟屏基础实现保留 | 管理入口和实际游戏回归 |
| Runtime 构建与 CI | 基座 Debian 13、镜像固定跟随上游 master，构建期校验更新方式契约 | 新架构双 ABI 镜像和 APK 从零构建验收 |

明确淘汰：Compose GUI、WebView GUI、旧 ParticleCode 编解码器、App 中的 SSH/TURN/EasyTier 传输、Linux 宿主管理服务、多套 ML 推理后端、旧预构建前端 dist 与私有 `android_update` overlay。
这些不作为功能回归恢复；用户原有的任务、设备、更新和管理能力需要由约定的新模块承接。

# Refactor feature gaps

The baseline is local Git revision `6e3a78c`. Existing old code does not establish that the old feature was device-tested.
This refactor remains incomplete. Compilation, simulated protocol tests, and visible buttons are not end-to-end acceptance.

Verified areas include clean-runtime startup and configuration persistence, virtual-display device operations, and the MNN OCR chain.
Slim deployment delivery, per-ABI APK selection, GitHub/CNB/MirrorChyan selection with automatic `deploy.yaml` channel sync,
and runtime wake-lock ownership have been reconnected; their validation scope must accompany any completion claim.
The runtime hot update is driven through the public WS `updater.*` channel, prefers MirrorChyan Git packs on the master line, and keeps plain Git as the fallback.

Remaining gaps include primary-display AP integration, on-device hot-update verification, full background recovery, overlays and screensavers,
widgets, diagnostics export, runtime build automation, complete remote integration, and several AP management operations.
The Chinese table records the concrete status and missing acceptance for each capability.

Retired implementations are not restored: Compose/WebView GUI, ParticleCode codecs, app SSH/TURN/EasyTier transports,
Linux host-management services, inference backends other than MNN, and the legacy prebuilt frontend dist plus the private `android_update` overlay.
Retained user capabilities must be implemented by the agreed new modules.
