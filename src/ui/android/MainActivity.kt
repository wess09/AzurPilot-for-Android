package com.azurpilot.ghio

import android.Manifest
import android.app.AlertDialog
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.provider.Settings
import android.text.SpannableString
import android.text.Spanned
import android.text.style.TypefaceSpan
import android.view.Surface
import android.view.WindowManager
import android.widget.Toast
import android.widget.ScrollView
import android.widget.TextView
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.ContextCompat
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import com.azurpilot.ghio.core.Core
import com.azurpilot.ghio.core.communication.ApiException
import com.azurpilot.ghio.core.config.AppTypeface
import com.azurpilot.ghio.core.overlay.screensaver.ScreenSaverOverlayManager
import com.azurpilot.ghio.core.shortcut.ShortcutIntents
import com.azurpilot.ghio.core.shortcut.ShortcutRequests
import com.azurpilot.ghio.core.widget.AzurPilotWidgetActionReceiver
import com.azurpilot.ghio.core.widget.AzurPilotWidgetUpdater
import com.azurpilot.ghio.ui.CameraQrViewFactory
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.conflate
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.*
import org.koin.android.ext.android.inject
import timber.log.Timber

/**
 * 唯一 GUI 宿主，只做 Flutter 通道、平台授权、相机画面和纹理接线。
 * Sole GUI host, limited to Flutter channels, system permissions, camera feed, and texture plumbing.
 */
class MainActivity : FlutterFragmentActivity() {
    private val core: Core by inject()
    private val shortcuts: ShortcutRequests by inject()
    private val screenSaver: ScreenSaverOverlayManager by inject()
    private var stream: Job? = null
    private var channel: MethodChannel? = null
    private var events: EventChannel? = null
    private val previewMutex = Mutex()
    private var preview: PreviewTexture? = null
    private var player: EmulatorPlayer? = null
    private var playGeneration = 0

    private fun endPlay() {
        playGeneration++
        player?.close()
        player = null
    }
    private var engine: FlutterEngine? = null
    private var permission: MethodChannel.Result? = null
    private var uiErrorDialog: AlertDialog? = null
    private var notificationPermissionResult: MethodChannel.Result? = null
    private val notificationPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        notificationPermissionResult?.success(if (granted) "true" else "false")
        notificationPermissionResult = null
    }
    private var pickConfigFileResult: MethodChannel.Result? = null
    private val pickConfigFile = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        val pending = pickConfigFileResult
        pickConfigFileResult = null
        if (pending == null) return@registerForActivityResult
        if (uri == null) {
            pending.success(null)
            return@registerForActivityResult
        }
        lifecycleScope.launch(Dispatchers.IO) {
            try {
                val maxBytes = 4 * 1024 * 1024
                val bytes = contentResolver.openInputStream(uri)?.use { input ->
                    val out = java.io.ByteArrayOutputStream()
                    val buf = ByteArray(8192)
                    var total = 0
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > maxBytes) throw IllegalArgumentException("配置文件过大（超过 4 MB）")
                        out.write(buf, 0, n)
                    }
                    out.toByteArray()
                } ?: throw IllegalStateException("无法读取所选文件")
                val fileName = queryDisplayName(uri) ?: uri.lastPathSegment ?: "config.json"
                if (!fileName.endsWith(".json", ignoreCase = true)) {
                    throw IllegalArgumentException("仅支持选择 .json 配置文件")
                }
                if (bytes.any { it == 0.toByte() }) {
                    throw IllegalArgumentException("配置文件无效：非文本 JSON 文件")
                }
                val text = bytes.toString(Charsets.UTF_8)
                val parsed = runCatching { Json.parseToJsonElement(text) }.getOrNull()
                if (parsed !is JsonObject || parsed.isEmpty()) {
                    throw IllegalArgumentException("配置文件不是合法的 JSON 对象")
                }
                val payload = buildJsonObject {
                    put("name", fileName)
                    put("content", text)
                }.toString()
                withContext(Dispatchers.Main) { pending.success(payload) }
            } catch (failure: Exception) {
                withContext(Dispatchers.Main) {
                    pending.error("FILE_READ_ERROR", failure.message ?: "读取配置文件失败", null)
                }
            }
        }
    }
    private var exportConfigFileResult: MethodChannel.Result? = null
    private var exportConfigFileContent: String? = null
    private val exportConfigFile = registerForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        val pending = exportConfigFileResult
        val content = exportConfigFileContent
        exportConfigFileResult = null
        exportConfigFileContent = null
        if (pending == null) return@registerForActivityResult
        if (uri == null || content == null) {
            pending.success(false)
            return@registerForActivityResult
        }
        lifecycleScope.launch(Dispatchers.IO) {
            try {
                contentResolver.openOutputStream(uri, "wt")?.use { out ->
                    out.write(content.toByteArray(Charsets.UTF_8))
                    out.flush()
                } ?: throw IllegalStateException("无法写入目标文件")
                withContext(Dispatchers.Main) { pending.success(true) }
            } catch (failure: Exception) {
                withContext(Dispatchers.Main) {
                    pending.error("FILE_WRITE_ERROR", failure.message ?: "导出配置文件失败", null)
                }
            }
        }
    }

    /** CPU 写入的预览纹理及其 Surface。 / Preview texture and its CPU-writable Surface. */
    private class PreviewTexture(val entry: TextureRegistry.SurfaceTextureEntry) {
        val surface = Surface(entry.surfaceTexture())

        fun release() {
            surface.release()
            entry.release()
        }
    }
    private var qrViewFactory: CameraQrViewFactory? = null
    private val cameraPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        permission?.success(granted); permission = null
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.attributes = window.attributes.apply {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
            }
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes = window.attributes.apply {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }
        handleShortcutIntent(intent)
    }
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShortcutIntent(intent)
    }
    private fun handleShortcutIntent(intent: Intent?) {
        if (intent?.action != ShortcutIntents.ACTION_SHORTCUT) return
        when (intent.getStringExtra(ShortcutIntents.EXTRA_ID)) {
            ShortcutIntents.ID_TOGGLE_RUNNER -> {
                Toast.makeText(this, R.string.shortcut_toggle_starting, Toast.LENGTH_SHORT).show()
                sendBroadcast(
                    Intent(this, AzurPilotWidgetActionReceiver::class.java)
                        .setAction(AzurPilotWidgetActionReceiver.ACTION_TOGGLE_RUNNER),
                )
            }
            ShortcutIntents.ID_SCREEN -> {
                shortcuts.post(ShortcutRequests.OPEN_SCREEN)
                channel?.invokeMethod("shortcut.navigate", ShortcutRequests.OPEN_SCREEN)
            }
            ShortcutIntents.ID_RUNNER_LOG -> {
                shortcuts.post(ShortcutRequests.OPEN_RUNNER_LOG)
                channel?.invokeMethod("shortcut.navigate", ShortcutRequests.OPEN_RUNNER_LOG)
            }
        }
    }
    override fun onResume() {
        super.onResume()
        core.refreshOverlayPermission()
    }
    override fun onStop() {
        endPlay()
        if (!core.appLock.isAuthenticating) core.appLock.lock()
        super.onStop()
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        engine = flutterEngine
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "azurpilot/host").also { it.setMethodCallHandler(::command) }
        events = EventChannel(flutterEngine.dartExecutor.binaryMessenger, "azurpilot/state").also { events ->
            events.setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    stream?.cancel()
                    stream = lifecycleScope.launch { repeatOnLifecycle(Lifecycle.State.STARTED) {
                        // 整份状态(含最多 500 条日志)的 JSON 序列化放到后台线程，主线程只负责投递，
                        // 避免高负载日志刷屏时 toString 占满主线程拖垮 Flutter 渲染。
                        // Serialize the full snapshot off the main thread; main only delivers it.
                        core.view.map { it.toString() }.flowOn(Dispatchers.Default).conflate()
                            .collect { sink.success(it) }
                    } }
                }
                override fun onCancel(arguments: Any?) { stream?.cancel(); stream = null }
            })
        }
        val factory = CameraQrViewFactory(this, this) { payload ->
            channel?.invokeMethod("qr.detected", payload)
        }
        qrViewFactory = factory
        flutterEngine.platformViewsController.registry.registerViewFactory("azurpilot/qr", factory)
    }
    private fun command(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "snapshot" -> { result.success(core.view.value.toString()); return }
            "ui.showFatalError" -> {
                val message = call.argument<String>("message").orEmpty().take(4096)
                val stack = call.argument<String>("stack").orEmpty().take(48_000)
                result.success(showUiError(message, stack))
                return
            }
            "appLock.status" -> {
                result.success(buildJsonObject {
                    put("required", core.appLock.isLockRequired(this@MainActivity))
                    put("supported", core.appLock.canAuthenticate(this@MainActivity))
                    put("unlocked", core.appLock.isUnlocked.value)
                }.toString())
                return
            }
            "appLock.authenticate" -> {
                val args = runCatching { Json.parseToJsonElement(call.arguments as? String ?: "{}").jsonObject }.getOrNull()
                val title = args?.get("title")?.jsonPrimitive?.contentOrNull ?: "身份验证"
                val subtitle = args?.get("subtitle")?.jsonPrimitive?.contentOrNull ?: "验证系统锁屏或生物识别以解锁 AzurPilot"
                core.appLock.authenticate(
                    activity = this,
                    title = title,
                    subtitle = subtitle,
                    onSuccess = { result.success(true) },
                    onError = { code, message -> result.error("AUTH_ERROR_$code", message.toString(), null) },
                    onCancel = { result.success(false) },
                )
                return
            }
            "shortcut.pending" -> { result.success(shortcuts.requests.value); return }
            "shortcut.consume" -> { result.success(shortcuts.consume()); return }
            "legal.read" -> {
                val args = runCatching { Json.parseToJsonElement(call.arguments as? String ?: "{}").jsonObject }.getOrNull()
                val doc = if (args?.get("doc")?.jsonPrimitive?.contentOrNull == "privacy") "privacy" else "terms"
                // 协议正文只维护英文版，界面语言不再影响条款内容。
                val text = assets.open("legal/en/$doc.txt").bufferedReader().use { it.readText() }
                result.success(text)
                return
            }
            "licenses.list" -> {
                val raw = assets.open("licenses/licenses.json").bufferedReader().use { it.readText() }
                result.success(raw)
                return
            }
            "widget.pin" -> {
                val args = runCatching { Json.parseToJsonElement(call.arguments as? String ?: "{}").jsonObject }.getOrNull()
                val isControl = args?.get("control")?.jsonPrimitive?.booleanOrNull ?: true
                result.success(AzurPilotWidgetUpdater.pinWidget(this, isControl))
                return
            }
            "screenSaver.show" -> { result.success(screenSaver.show()); return }
            "screenSaver.hide" -> { screenSaver.hide(); result.success(true); return }
            "overlay.openSettings" -> {
                startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                result.success(true)
                return
            }
            "battery.openSettings" -> {
                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                result.success(true)
                return
            }
            "system.accessibility" -> { startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)); result.success("null"); return }
            "system.developerSettings" -> {
                startActivity(Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS))
                result.success("null")
                return
            }
            "system.notificationPermission" -> {
                if (android.os.Build.VERSION.SDK_INT < 33 ||
                    ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
                    result.success("true")
                } else if (notificationPermissionResult != null) {
                    result.error("BUSY", "正在等待通知授权", null)
                } else {
                    notificationPermissionResult = result
                    notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
                }
                return
            }
            "system.openUrl" -> {
                val raw = runCatching { Json.parseToJsonElement(call.arguments as? String ?: "{}").jsonObject }.getOrNull()
                val url = raw?.get("url")?.jsonPrimitive?.contentOrNull
                // 只放行网页链接，避免把任意 scheme 交给系统解析。
                if (url == null || !(url.startsWith("https://") || url.startsWith("http://"))) {
                    result.error("INVALID_URL", "仅支持 http/https 链接", null)
                    return
                }
                val opened = runCatching {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                }.isSuccess
                if (opened) result.success(true) else result.error("NO_BROWSER", "没有可用的浏览器", null)
                return
            }
            "camera.permission" -> {
                if (ContextCompat.checkSelfPermission(this, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) result.success(true)
                else if (permission == null) { permission = result; cameraPermission.launch(Manifest.permission.CAMERA) }
                else result.error("BUSY", "正在申请相机权限", null)
                return
            }
            "camera.torch" -> {
                val enabled = call.arguments as? Boolean ?: false
                result.success(qrViewFactory?.setTorch(enabled) ?: false)
                return
            }
            "camera.zoom" -> {
                val ratio = (call.arguments as? Number)?.toFloat() ?: 1.0f
                result.success(qrViewFactory?.setZoom(ratio) ?: 1.0)
                return
            }
            "camera.zoomRange" -> {
                result.success(qrViewFactory?.getZoomRange())
                return
            }
            "camera.focus" -> {
                val nx = call.argument<Number>("x")?.toFloat() ?: 0.5f
                val ny = call.argument<Number>("y")?.toFloat() ?: 0.5f
                result.success(qrViewFactory?.focusAt(nx, ny) ?: false)
                return
            }
            "camera.exposure" -> {
                val idx = (call.arguments as? Number)?.toInt() ?: 0
                result.success(qrViewFactory?.setExposure(idx) ?: 0)
                return
            }
            "camera.exposureRange" -> {
                result.success(qrViewFactory?.getExposureRange())
                return
            }
            "config.pickFile" -> {
                if (pickConfigFileResult != null) {
                    result.error("BUSY", "正在选择配置文件", null)
                } else {
                    pickConfigFileResult = result
                    pickConfigFile.launch(arrayOf("application/json"))
                }
                return
            }
            "config.exportFile" -> {
                if (exportConfigFileResult != null) {
                    result.error("BUSY", "正在导出配置文件", null)
                } else {
                    val payload = Json.parseToJsonElement(call.arguments as String).jsonObject
                    val fileName = payload["fileName"]?.jsonPrimitive?.contentOrNull?.takeIf { it.isNotBlank() } ?: "ap.json"
                    val content = payload["content"]?.jsonPrimitive?.contentOrNull ?: ""
                    exportConfigFileResult = result
                    exportConfigFileContent = content
                    exportConfigFile.launch(fileName)
                }
                return
            }
        }
        lifecycleScope.launch {
            try {
                when (call.method) {
                    "play.open" -> {
                        endPlay()
                        val generation = playGeneration
                        val (key, response) = core.openEmulator(call.arguments as String)
                        check(playGeneration == generation && lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED))
                        val entry = requireNotNull(engine).renderer.createSurfaceTexture()
                        try {
                            val session = EmulatorPlayer(this@MainActivity, entry, key,
                                response.getValue("payload").jsonPrimitive.content)
                            player = session
                            session.start()
                            result.success(entry.id())
                        } catch (e: Exception) {
                            entry.release()
                            throw e
                        }
                    }
                    "play.status" -> result.success(player?.status())
                    "play.input" -> {
                        player?.input(requireNotNull(call.argument<List<Int>>("points")),
                            call.argument<Int>("key") ?: 0, call.argument<Boolean>("move") == true)
                        result.success(null)
                    }
                    "play.close" -> {
                        endPlay()
                        result.success(null)
                    }
                    "device.screenshot" -> {
                        check(core.view.value["local"]?.jsonPrimitive?.boolean == true)
                        result.success(core.device.screenshot())
                    }
                    "device.preview.attach" -> previewMutex.withLock {
                        check(core.view.value["local"]?.jsonPrimitive?.boolean == true)
                        val dev = core.device.state.value
                        // 默认 SurfaceProducer 可能使用 GPU 专用 ImageReader，无法保证 native CPU 写入。
                        val current = preview ?: PreviewTexture(requireNotNull(engine).renderer.createSurfaceTexture()).also {
                            preview = it
                        }
                        try {
                            current.entry.surfaceTexture().setDefaultBufferSize(dev.width, dev.height)
                            core.device.setPreviewSurface(current.surface)
                            Timber.tag("DevicePreview").i("Attached texture=%d display=%s size=%dx%d", current.entry.id(), dev.displayId, dev.width, dev.height)
                            result.success(current.entry.id())
                        } catch (failure: Exception) {
                            if (preview === current) releasePreview()
                            throw failure
                        }
                    }
                    "device.preview.detach" -> previewMutex.withLock {
                        if (preview != null) {
                            try {
                                core.device.setPreviewSurface(null)
                            } finally {
                                releasePreview()
                            }
                        }
                        result.success(null)
                    }
                    else -> {
                        val args = call.arguments as? String ?: "{}"
                        result.success(core.submit(call.method, Json.parseToJsonElement(args).jsonObject).await().toString())
                    }
                }
            } catch (cancelled: CancellationException) { result.error("CANCELLED", "界面连接已取消", null); throw cancelled }
            catch (failure: Exception) { result.error((failure as? ApiException)?.code ?: "HOST_ERROR", failure.message ?: "操作失败", null) }
        }
    }
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        endPlay()
        notificationPermissionResult?.error("CANCELLED", "界面已关闭", null)
        notificationPermissionResult = null
        pickConfigFileResult?.error("CANCELLED", "界面已关闭", null)
        pickConfigFileResult = null
        exportConfigFileResult?.error("CANCELLED", "界面已关闭", null)
        exportConfigFileResult = null
        exportConfigFileContent = null
        stream?.cancel(); channel?.setMethodCallHandler(null); events?.setStreamHandler(null)
        uiErrorDialog?.dismiss(); uiErrorDialog = null
        releasePreview(); engine = null
        permission?.error("CANCELLED", "界面已关闭", null); permission = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** Flutter 树不可用时用独立的 Android 弹窗恢复界面。 / Recovers the UI in an Android dialog when the Flutter tree is unusable. */
    private fun showUiError(message: String, stack: String): Boolean {
        if (isFinishing || isDestroyed || message.isBlank()) return false
        if (uiErrorDialog?.isShowing == true) return true
        val report = listOf(message, stack).filter(String::isNotBlank).joinToString("\n\n")
        val inset = (20 * resources.displayMetrics.density).toInt()
        val miSans = AppTypeface.miSans(this)
        val title = SpannableString(getString(R.string.flutter_ui_error)).apply {
            setSpan(TypefaceSpan(Typeface.create(miSans, Typeface.BOLD)), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
        val content = ScrollView(this).apply {
            addView(TextView(this@MainActivity).apply {
                typeface = miSans
                text = report
                textSize = 13f
                setTextIsSelectable(true)
                setPadding(inset, inset, inset, inset)
            })
        }
        val dialog = AlertDialog.Builder(this)
            .setTitle(title)
            .setView(content)
            .setCancelable(false)
            .setNeutralButton(R.string.settings_info_copy, null)
            .setPositiveButton(R.string.flutter_reload_ui) { _, _ -> recreate() }
            .show()
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).typeface = miSans
        dialog.getButton(AlertDialog.BUTTON_NEUTRAL).typeface = miSans
        dialog.getButton(AlertDialog.BUTTON_NEUTRAL).setOnClickListener {
            val clipboard = getSystemService(ClipboardManager::class.java) ?: return@setOnClickListener
            clipboard.setPrimaryClip(ClipData.newPlainText("AzurPilot", report))
            Toast.makeText(this, R.string.settings_info_copied, Toast.LENGTH_SHORT).show()
        }
        uiErrorDialog = dialog
        return true
    }

    private fun queryDisplayName(uri: Uri): String? = runCatching {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
            if (idx >= 0 && cursor.moveToFirst()) cursor.getString(idx) else null
        }
    }.getOrNull()

    private fun releasePreview() {
        val current = preview ?: return
        preview = null
        current.release()
        Timber.tag("DevicePreview").i("Released texture=%d", current.entry.id())
    }
}
