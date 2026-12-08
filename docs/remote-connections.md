# 远程连接

App 使用 Cloudflare 注册服务完成公网设备发现和配对。配对后的通信优先尝试公网 IP 直连（包括 IPv6），
失败后尝试 WebRTC P2P，最后使用 Cloudflare 隧道。

在配置页的「AzurPilot 设置」中启用 Cloudflare，保存后重启该 AzurPilot。
开关与密码通过 `settings.patch` 写入 AP；状态来自 `settings.get`，宿主不保存另一份业务设置。
入口就绪后，通过 `remote.pair.create` 生成标准二维码，`remote.pair.status` 确认领取，
`remote.clients` 和 `remote.revoke` 管理授权。
AP 当前 API 将二维码密钥字段命名为 `particle_secret`；这里只使用字段数据生成标准二维码。

另一台 App 在管理页扫码：

1. 只向注册服务提交标准 `azurpilot://pair?secret=…` 中的一次性密钥。
2. 将稳定设备入口和独立访问凭据保存到 Android Keystore 加密的免备份存储。
3. 连接时读取注册服务提供的设备地址，并行探测可用的公网直连地址。直连不可用时，尝试启用的 P2P 通道。
4. 核对 `/healthz` 的协议版本和设备身份，通过后才建立 WebSocket 并登录。设备公布 HTTP 地址时，直连使用明文 WebSocket。
   直连和 P2P 均不可用时，请求启动 Cloudflare 隧道，最多等待两分钟。
5. 断线后重新解析地址并恢复订阅，每 15 秒调用 `system.ping` 检查授权。

切回本机不会丢失已配对设备。移除本地记录只删除本机保存的入口；撤销授权通过 AP API 完成。
默认注册服务为 `https://remote.azurpilot.com`。临时 Cloudflare 地址不作为设备身份持久保存。

协议测试使用本机 HTTPS 注册服务和真实 WebSocket 对端，覆盖冷启动、失效地址、身份不匹配、
过期二维码、取消连接、授权撤销和换址重连；这些测试不代表已经完成公网双设备联调。

# Remote connections

The app uses the Cloudflare registry for public device discovery and pairing. Paired connections try
public IP candidates, including IPv6, then WebRTC P2P and finally the Cloudflare tunnel.

Enable Cloudflare in AzurPilot settings, then restart that AP instance. Settings, remote status,
pairing QR creation, pairing status, client listing, and revocation use AP's standard APIs.
The app does not maintain separate AP business settings. The AP API currently calls the QR secret
field `particle_secret`; its value is encoded as a standard QR payload without a custom code format.

Scanning claims a per-client credential from the registry. Stable device entries and credentials
are encrypted using Android Keystore in no-backup storage. Every connection resolves current routes
and checks AP health, protocol version, and device identity before sending credentials. Direct
connections use plaintext WebSockets when the device advertises HTTP. The client waits up to two
minutes to start the fallback Cloudflare tunnel. Reconnection resolves routes again and restores
subscriptions. A 15-second API heartbeat detects revoked authorization.

Switching to local AP preserves saved devices. Removing a saved record affects local storage only;
AP authorization is revoked through the AP API. The default registry is `https://remote.azurpilot.com`.
Temporary Cloudflare URLs are never persisted as paired identities.

Contract tests use local HTTPS registries and real WebSocket peers. They cover cold starts,
stale addresses, identity mismatches, expired QR codes, cancellation, revocation, and reconnection.
They do not establish successful public-network pairing between two physical devices.
