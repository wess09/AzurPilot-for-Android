# PhoneMaa 设备交接 / Device handoff

## 中文

### 范围与前提

本功能只支持 AP **后台虚拟屏**，不支持主屏无障碍模式。沿用 AP 单线程调度器和
`127.0.0.1:22301` 的 UTF-8 换行 JSON TCP 桥，不是 HTTP；不新增调度器、任务队列、
全局互斥锁，也不从 PRoot 派生 adb。桥保持在线，以便 Python 在 AP 释放后单独使用现有
`shell` 强停 AL 并确认已停止。AP 外壳、PRoot、keepalive 不因交接主动退出。

Maa 的外部入口固定为 `com.aliothmoon.maafw.external.ExternalRunActivity`，必须已安装、
启用、exported，并声明 `android.permission.DUMP`。Android PM 和 AM 操作只经现有特权
进程；不跳转权限向导。预先配置 Maa 自己的运行权限、资源、任务、触控与采集方式。
DUMP 不独占 root/shell，平台应用或通过 adb 授权的应用也可能持有它。

### 四个请求

`ping.capabilities.phoneMaa` 为协议版本整数 `1`。`ping.phoneMaa` 包含无密钥的
`blocked` 和 `stage`，并保留当前 `displayId`。`run_id` 匹配 `[A-Za-z0-9._:-]{1,128}`。
请求仍可带 `id`，响应原样回显。

```json
{"method":"phone_maa_release","run_id":"example-1"}
{"method":"phone_maa_run","run_id":"example-1","timeout_s":3600,"host":{"package":"com.example.maa","entry":"com.aliothmoon.maafw.external.ExternalRunActivity","args":{"profile":"","tasks":["任务真实名称"],"options":{}}}}
{"method":"phone_maa_status","run_id":"example-1"}
{"method":"phone_maa_restore","run_id":"example-1"}
```

- 调用顺序：release → **独立 shell 强停 AL 且确认停止** → run → status 轮询 → restore →
  AP 既有 Restart。Android release/run 不代替 AL 停止确认。
- `timeout_s` 是 run **顶层**必需整数，1..86400；传给 Maa，自 External 受理起包含准备和运行。
  AP 的等待超时不是排空证据。
- `profile` 必须是字符串；空串使用 Maa 当前配置；非空按 id 或唯一名称查找。
- `tasks` 可省略，沿用 Maa enabled 列表；若提供，必须是非空的真实任务名字符串数组。
- `options` 可省略，否则为 object；具体形状
  `{taskName:{optionName:caseString|caseString[]|{inputField:string}}}` 由 Maa 校验，未知或不适用项拒绝。
- args 限定 profile/tasks/options。Activity 请求上限约 32 KiB，TCP 行上限沿用 64 KiB。
- 同一 run 重复 release/run/restore 不二次启动；run 的 package、entry、profile、tasks、
  options、timeout_s 都参与规范化后的幂等比较。不同 active run 返回 busy。
- 仅保留一个 active run 和上一个 restored run；跨更早历史的重放不保证幂等，调用方必须生成全新 run_id。

典型响应：

```json
{"ok":true,"run_id":"example-1","stage":"released","launched":false,"drained":false,"ap_released":true,"display_id":-1}
{"ok":true,"run_id":"example-1","stage":"terminal","launched":true,"drained":true,"success":true,"error":"","ap_released":true,"display_id":-1}
{"ok":false,"run_id":"example-1","stage":"running","code":"drain_unknown","error":"Maa native drain is not confirmed; AP remains blocked"}
```

`drained` 指 Maa 的终态，不是 AP 释放标志；release 成功检查 `ok`、`stage`、`ap_released`。
`success` 始终保留 Maa 的业务结果，与是否安全归还分开；True 且 drained=false 仍必须停止当前 worker，
不能改记成业务 False。restore 成功后 ap_released=false。哨兵写入失败会返回 release_failed；若未实际
生成哨兵，后续 restore 的删除检查仍会返回 restore_failed 并保留内存闸门，不伪报恢复成功。
`launched` 只记录 ActivityManager 的非负启动响应，**不是 native 完成证明**。
阶段还可能包括 `releasing`、`launch_failed`、`blocked`、`running`、`restored`。
错误 code 包括 `invalid_request`、`unsupported_mode`、`busy`、`unknown_run`、`host_mismatch`、
`invalid_stage`、`release_failed`、`host_unavailable`、`launch_rejected`、`launch_unknown`、
`drain_unknown`、`restore_failed`、`bridge_failure`。失败仍提供 stage/code；不返回 Intent 或请求参数。

### 真实资源边界与认证

release 在原有 `BridgeServer.DEVICE_LOCK` 内先写入不含 nonce 的哨兵、拒绝新共享通道，
取消未结束的手动触控，停止 AP watchdog/SDK 搬屏/显示保活，释放 VD 与 native capturer。
随后最多等待 3.5 秒，确认旧共享线程已结束 memcpy、解除映射、关闭 FD，并检查 VD 不存在、
native 帧计数为零，才报告 released。native 自身释放沿用现有 reader/writer 排空逻辑；它可能
阻塞，不把本地超时伪装成释放成功。watchdog/SDK 的 tick、TCP 设备动作与手动 AIDL 输入复用
同一设备锁；取消协程本身不当作排空。锁顺序为设备锁 → 显示生命周期锁。

run 在 Android 内生成 32 随机字节的 Base64URL nonce，无 padding。只经显式 Activity 的
`phone_maa_request` JSON extra 交给所选 Maa 包，包含 version=1、run_id、nonce、result_package、
result_action、profile、timeout_s 及可选 tasks/options。不走 Intent URI shell fallback，不记录
Intent、参数或包含参数的反射异常。nonce 不返回 Python/status，不落盘，不进诊断日志。

Maa 向 result_package 显式发送 action=`org.maafw.phone_maa.RESULT` 的广播，extras 为
run_id/nonce/success/drained/error。真实 App Context 的 exported receiver 有界解析后，使用
追加的 AIDL transaction 79 转发到已经连接的特权服务。服务检查 Binder 调用者确实为 AP App UID，
然后按 run/nonce 验证；API34 的原始发送者 UID 若可用，还须与预先解析的 Maa UID 一致。
API≤33 不使用 onReceive 的 Binder UID 冒充原发送者。包名自报、action、run_id 都不是认证。

Maa 只能在 **TaskerRunning=0 → TaskerDestroy → ControllerDestroy → ResourceDestroy →
stopVirtualDisplay/capture** 全部成功之后报告 drained=true。AP 不直接观察 Maa 内部 native 对象，
因此此保证必须由对端实现及实机测试验证。收到 drained=false、失联、force-stop 或等待超时都
禁止归还。可信终态失败但 drained=true 可以归还；明确未尝试启动也可以归还。

restore 使用现有 VD 生命周期重新建立 AP native 采集与共享服务，成功后才删除哨兵并开放设备，
重新报告实际 display_id；不复用旧 displayId，不自行启动游戏，由核心的既有 Restart 处理。
恢复或哨兵删除失败会再次停掉 AP 采集并保持阻塞。App 周期 ping 只更新快照，不自动建屏；
启动按钮、预览输入、分辨率设置与主屏桥也受闸门限制。

既有 [android_capture.py](../rootfs/overlays/android_capture.py) 每次截图都先请求新帧；服务关闭旧 socket
后，客户端会关闭旧 mmap 并重新协商 FD，不依赖 APDevice 被重新创建。若重连仍失败则回退 TCP，
30 秒后重试共享通道；不会持续返回旧映射。原有 [共享帧测试](../rootfs/tests/test_android_capture.py)
13 项全部通过，覆盖断连重开、快照独立性、FD 关闭及回退；这些模拟测试不能替代真机 FD/SELinux 验证。

### 异常重启与安全边界

单个哨兵位于 App 外部 files 目录的 `phone_maa.pending`，只记录 run_id；写入失败不能启动 Maa。
若 App 或特权进程重启丢失内存 nonce，哨兵保留并返回 drain_unknown，不因超时或进程消失自动删除。
需要人工先确认 Maa native/采集确实不再运行，再恢复 AP；本版本没有自动清除或远程复位命令。
不要仅凭 `force-stop` 就删除哨兵。设备断电、存储故障及 ROM 对 shell 外部目录写权限必须实机验证；
不存在 Android 全版本/全 ROM 的持久化保证。

22301 **现有桥无鉴权且提供特权 shell**。本补丁不修复该既有信任边界；能滥用 shell 的同机攻击者
不在 nonce 防伪广播的保护范围内。25548 的 runtime token 与共享帧 UNIX same-UID 检查不保护22301。
不要把新 nonce 机制描述成整个桥已认证。

### 验证与兼容性

推荐编译：`gradlew.bat :app:compileDebugKotlin -x verifyBundledAzurPilotRuntime`。
本 checkout 还缺 OCR 二进制，且其校验 task 被 packageDebugResources 前缀匹配带入；首轮因此在
verifyBundledOcrRuntime 失败。纯 Kotlin 检查另加 `-x verifyBundledOcrRuntime` 后成功；这不证明 APK
资源齐全或可以发布。不运行含孤立 stub 的 `:app:testDebugUnitTest`。本实现不安装到手机、不提交上游。

实机必须覆盖：①单独 Maa 正常/失败且真排空；②release 后所有 AP 通道静止；③AL 强停失败只恢复 AP、
不启动 Maa；④Maa 未安装/拒绝/unknown launch；⑤伪造/过期/重复/错误 UID 结果；⑥Maa 超时/断线/取消
不盲目恢复；⑦可信排空后 AP 重建新 displayId 并经 Restart 继续；⑧双击/不同 run busy；⑨任一进程
在各阶段死亡后哨兵保留；⑩共享 memcpy/手动触控/看门狗与 release 并发。

基线是 Android 官方 HEAD fd703f1、bundled core bfef1e2。用户的本地同签 APK 另有共享帧修复和
3/6/9 秒焦点重试；官方 overlay 只有一次 focus。此次不移植、不覆盖、不宣称等价；合并到该本地
分支前需单独核对这些差异，不得用此补丁替换并丢失已验证的本地修复。

## English

### Contract and scope

PhoneMaa supports AP's **background virtual display only**, not primary-display accessibility automation.
It reuses the single-threaded AP scheduler and newline-delimited JSON over TCP `127.0.0.1:22301` (not HTTP).
There is no new scheduler, task queue, global lock or PRoot-spawned adb. The bridge stays alive so Python can
separately force-stop AL through the existing shell endpoint and positively confirm it stopped.

Use the four requests shown above: release → separate AL stop/check → run → status → restore → existing AP
Restart. `ping.capabilities.phoneMaa=1`; `ping.phoneMaa` exposes only blocked/stage. `run_id` is 1–128 ASCII
characters matching the documented pattern; request id echo is unchanged.

`phone_maa_run.timeout_s` is a required **top-level integer**, 1–86400, passed to Maa for its preparation and
execution deadline. profile is a required string (empty means current profile); optional tasks is a nonempty
array of canonical task names, and optional options is an object. Maa validates applicable task options and
profile ID/unique-name resolution. All host fields, normalized args and timeout participate in duplicate-run
comparison. A duplicate cannot launch twice; a different active run is busy. Only one active and one last
restored record are retained, so callers must use fresh run IDs beyond this bounded history.

The fixed entry is `com.aliothmoon.maafw.external.ExternalRunActivity`; PackageManager requires an enabled,
exported Activity protected by DUMP. DUMP is **not exclusive to root/shell**. Configure Maa permissions and
resources beforehand. No permission wizard is opened. `drained` describes Maa, while `ap_released` describes
AP. success preserves Maa's business result independently of drained: true with drained=false still stops
the worker rather than turning the business result into false. ap_released becomes false after a successful
restore. A nonnegative ActivityManager result only establishes launch acknowledgement, never native completion.
The error codes and example payloads above are normative. Activity payloads are bounded near 32 KiB and the
existing TCP line limit remains 64 KiB. Unknown args are rejected; secrets/args are absent from responses.

### Lifetime, authentication and recovery

Release uses the existing DEVICE_LOCK: write a secret-free sentinel, stop admitting shared clients, cancel
manual touches, stop watchdog/repatriation/display keepalive, then release AP VD/native capture. It waits up
to 3.5 seconds for shared workers to finish copying, unmap and close their descriptors, and verifies no VD
and zero native frame count. Native teardown retains its existing reader/writer drain and may itself block;
a timeout is never a fake success. Watchdog and repatriation ticks now use the same device lock, since coroutine
cancellation alone does not finish an in-flight Binder call. Lock order is device → display lifecycle.

Android generates a fresh 32-byte Base64URL nonce. The explicit Activity receives it only in the
phone_maa_request JSON extra with version/run_id/result_package/result_action/profile/timeout_s and optional
tasks/options. A strict ActivityManager reflection path never logs or swallows a secret-bearing launch failure;
there is no Intent-URI shell fallback. Nonces are never returned to Python, persisted, or logged.

Maa sends an explicit package-targeted broadcast with action org.maafw.phone_maa.RESULT and the documented
run_id/nonce/success/drained/error extras. A real-app receiver forwards bounded fields over appended AIDL
transaction 79 only to an existing connection. The service verifies the real AP app's Binder UID, the run and
nonce; available API34 original sender UID must additionally match the recorded Maa UID. Old-Android onReceive
Binder UID is not treated as original broadcaster identity. Self-reported package, action and run ID do not
authenticate completion.

Maa must report drained=true only after TaskerRunning=0, TaskerDestroy, ControllerDestroy, ResourceDestroy,
and capture/virtual-display stop have actually completed. AP relies on that authenticated peer assertion;
on-device testing must verify the peer implementation. Timeout, cancellation, disconnection, force-stop, and
drained=false do not permit restoration. A drained failure or a definitely never-attempted launch may restore.
A reflection/Binder launch exception is delivery-unknown and cannot safely retry or restore.

Restore recreates AP capture/shared services through the existing lifecycle, then deletes the sentinel and
unblocks operations. It returns the actual fresh display ID; the core's existing Restart recovers the game.
Any restore/delete failure stops AP capture again and keeps ownership blocked. App ping updates snapshots only;
UI start, preview input, resolution and the primary bridge are gated.

The existing [android_capture.py](../rootfs/overlays/android_capture.py) requests a fresh frame on every capture.
Closing the old server socket makes it close its old mmap and renegotiate a new descriptor, without requiring
APDevice recreation. A failed reconnect falls back to TCP and retries shared capture after 30 seconds rather
than reading a stale mapping indefinitely. All 13 existing [capture tests](../rootfs/tests/test_android_capture.py)
passed, including disconnect/reopen, snapshot ownership, descriptor closure and fallback. These mocks do not
replace on-device descriptor/SELinux validation.

The external-files phone_maa.pending sentinel contains only run_id. A failed write returns release_failed;
if no file was created, a later restore still fails its deletion check with restore_failed and retains the
in-memory guard rather than pretending success. A process restart loses the nonce but
retains the sentinel and fails closed with drain_unknown. There is no automatic deletion or remote reset.
Manual recovery requires independent confirmation that Maa native/capture resources are gone; force-stop
alone is not proof. External-directory permissions, storage failure and power-loss durability need device/ROM
verification; no universal Android/ROM persistence guarantee is claimed.

The pre-existing TCP bridge is unauthenticated and exposes privileged shell. Nonces stop unsolicited forged
completion broadcasts; they do **not** secure an endpoint whose attacker already has that shell. Runtime25548
tokens and same-UID UNIX capture do not secure TCP22301.

### Validation and local-patch compatibility

Use the compile command above; do not run orphaned Android unit tests. The first build in this checkout
failed verifyBundledOcrRuntime because its OCR binary assets are absent and packageDebugResources inherits
the verification task via a broad name-prefix match. Adding -x verifyBundledOcrRuntime made Kotlin compilation
succeed; it does not demonstrate complete or releasable APK assets. No phone installation or upstream
submission is part of this patch. Device acceptance must cover independent Maa success/failure/drain, AP release
quiescence, AL stop failure, launch rejection/uncertainty, forged/stale/duplicate/wrong-UID results, timeouts and
process loss, fresh-display AP Restart, duplicate/busy requests, persistent crash blocking, and release races
with shared copy/manual input/watchdogs.

This patch is based on official Android fd703f1 with bundled core bfef1e2. The user's same-signature local APK
has additional shared-frame fixes and 3/6/9-second focus retries, whereas the official overlay has one focus
attempt. Those changes are not ported or declared equivalent here. Review and preserve them separately before
merging into that local branch; do not replace known-good local fixes with this baseline.
