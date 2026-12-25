package com.azurpilot.ghio.core.manage

import android.app.Application
import com.azurpilot.ghio.BuildConfig
import com.azurpilot.ghio.constant.AppPaths
import com.azurpilot.ghio.core.Core
import com.azurpilot.ghio.core.communication.CommunicationPort
import com.azurpilot.ghio.core.communication.WebSocketClient
import com.azurpilot.ghio.core.communication.PairingClient
import com.azurpilot.ghio.remoteaccess.EasyTierPeer
import com.azurpilot.ghio.core.runtime.RuntimePort
import com.azurpilot.ghio.core.runtime.RuntimeProcess
import com.azurpilot.ghio.coredevice.DeviceController
import com.azurpilot.ghio.coreml.ModelService
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.map
import org.koin.android.ext.koin.androidContext
import org.koin.core.context.startKoin
import org.koin.dsl.module
import timber.log.Timber

/**
 * 应用组成根，只创建唯一实例并启动 Core；工作进程不初始化 GUI 或本机 Runtime。
 * Application composition root. Workers never initialize GUI or a local runtime.
 */
class ApplicationHost : Application() {
    override fun onCreate() {
        super.onCreate()
        if (getProcessName() != packageName) return
        AppPaths.init(this)
        com.azurpilot.ghio.core.log.CrashHandler(this).install()
        val logWriter = com.azurpilot.ghio.core.log.AppLogWriter(this)
        com.azurpilot.ghio.core.log.LogTreeHolder(logWriter).setup()
        logWriter.setup()

        val applicationScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate + CoroutineExceptionHandler { _, failure ->
            Timber.e(failure, "Uncaught coroutine failure")
        })
        applicationScope.launch(Dispatchers.IO) {
            com.azurpilot.ghio.core.log.LogCleaner.clean(
                roots = listOf(
                    com.azurpilot.ghio.constant.AppPaths.LOG_DIR,
                    com.azurpilot.ghio.constant.AppPaths.DEBUG_DIR,
                    com.azurpilot.ghio.constant.AppPaths.AP_LOG_DIR,
                ),
                activeLogFile = logWriter.activeFile(),
            )
        }
        com.azurpilot.ghio.core.keepalive.FairMemoryAdaptation(this).start()

        val koin = startKoin {
            androidContext(this@ApplicationHost)
            modules(module {
                single { applicationScope }
                single<CommunicationPort> { WebSocketClient(get()) }
                single {
                    val peer = EasyTierPeer(androidContext())
                    PairingClient(easyTierOnly = BuildConfig.EASYTIER_ONLY, openPeer = peer::connect)
                }
                single<RuntimePort> { RuntimeProcess(get()) }
                single { HostPreferences(androidContext()) }
                single { logWriter }
                single { com.azurpilot.ghio.core.log.LogExportService(androidContext()) }
                single {
                    val prefs: HostPreferences = get()
                    com.azurpilot.ghio.core.auth.AppLockManager { prefs.state.value.appLockEnabled }
                }
                single {
                    val prefs: HostPreferences = get()
                    val lock: com.azurpilot.ghio.core.auth.AppLockManager = get()
                    com.azurpilot.ghio.core.keepalive.KeepAliveManager(
                        context = androidContext(),
                        enabledFlow = prefs.state.map { it.keepAliveEnabled },
                        isEnabledNow = { prefs.state.value.keepAliveEnabled },
                        scope = get(),
                        onScreenOff = { lock.lock() },
                    )
                }
                single { RuntimeInstaller(filesDir.resolve("runtime")) }
                single { RuntimeManager(androidContext(), get(), get(), get()) }
                single { ArtifactDownloader(cacheDir.resolve("updates")) }
                single { UpdateManager(androidContext(), get(), get(), get()) }
                single { DeviceController(androidContext(), get()) }
                single { ModelService(androidContext()) }
                single { DeviceManager(get()) }
                single { Core(get(), get(), get(), get(), get(), get(), get(), get(), get(), get(), get(), get(), get(), get(), get()) }
                single { com.azurpilot.ghio.core.shortcut.ShortcutRequests() }
                single { com.azurpilot.ghio.core.overlay.border.BorderOverlayManager(androidContext()) }
                single {
                    val prefs: HostPreferences = get()
                    val core: Core = get()
                    com.azurpilot.ghio.core.overlay.screensaver.ScreenSaverOverlayManager(
                        context = androidContext(),
                        viewFlow = core.view,
                        brightnessFlow = prefs.state.map { it.screenSaverBrightness },
                        autoShowFlow = prefs.state.map { it.screenSaverAuto },
                    )
                }
                single {
                    val core: Core = get()
                    com.azurpilot.ghio.core.overlay.OverlayController(
                        context = androidContext(),
                        viewFlow = core.view,
                        borderManager = get(),
                        screenSaverManager = get(),
                    ) { method, args, complete ->
                        applicationScope.launch {
                            complete(runCatching { core.submit(method, args).await() }.exceptionOrNull())
                        }
                    }
                }
            })
        }.koin

        val keepAlive = koin.get<com.azurpilot.ghio.core.keepalive.KeepAliveManager>()
        val overlays = koin.get<com.azurpilot.ghio.core.overlay.OverlayController>()
        com.azurpilot.ghio.coredevice.accessibility.AccessibilityHelperService.onConnectedCallback.set {
            keepAlive.onAccessibilityConnected()
        }
        com.azurpilot.ghio.coredevice.accessibility.AccessibilityHelperService.onDisconnectedCallback.set {
            keepAlive.onAccessibilityDisconnected()
        }
        com.azurpilot.ghio.coredevice.accessibility.AccessibilityHelperService.onVolumeUpDownPressed.set {
            overlays.onVolumeComboPressed()
        }
        keepAlive.start()
        overlays.setup()
        applicationScope.launch { koin.get<Core>().start() }
    }
}
