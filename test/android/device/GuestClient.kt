package com.azurpilot.ghio.device

import android.content.Context
import com.azurpilot.ghio.coreml.ModelService
import java.io.File
import java.util.concurrent.TimeUnit

/** 测试从实际 Linux AP 包发起协议请求，不提供生产代理或替代服务。 / Tests protocol requests from the actual Linux AP package without production proxies or substitute services. */
internal fun guestClient(context: Context, source: String, models: ModelService? = null): String {
    val root = context.filesDir.resolve("runtime/current")
    check(root.resolve(".host-installation").isFile)
    val native = File(context.applicationInfo.nativeLibraryDir)
    val command = mutableListOf(native.resolve("libproot.so").path, "--link2symlink", "-r", root.path,
        "-w", "/opt/azurpilot", "-b", "/dev:/dev", "-b", "/proc:/proc", "-b", "/sys:/sys")
    command += listOf("-b", "${context.filesDir.resolve("azurpilot/overlays").path}:/opt/azurpilot/android_overlays")
    for (name in listOf("config", "log", "screenshots")) {
        command += listOf("-b", "${context.filesDir.resolve("azurpilot/$name").path}:/opt/azurpilot/$name")
    }
    command += listOf("-b", "${root.resolve("opt/azurpilot/config/template.json").path}:/opt/azurpilot/config/template.json",
        ".venv/bin/python", "-c", source)
    val output = context.cacheDir.resolve("guest-functional-test.log")
    val child = ProcessBuilder(command).redirectErrorStream(true).redirectOutput(output).apply {
        environment().putAll(mapOf(
            "PATH" to "/opt/azurpilot/.venv/bin:/usr/local/bin:/usr/bin:/bin", "HOME" to "/root",
            "LD_LIBRARY_PATH" to native.path, "PROOT_LOADER" to native.resolve("libproot-loader.so").path,
            "PROOT_TMP_DIR" to context.cacheDir.resolve("proot").path, "PROOT_NO_SECCOMP" to "1",
            "PYTHONDONTWRITEBYTECODE" to "1", "PYTHONUNBUFFERED" to "1", "AZURPILOT_ANDROID" to "1",
            "PYTHONPATH" to "/opt/azurpilot/android_overlays:/opt/azurpilot",
        ))
        if (models != null) environment().putAll(mapOf("AZURPILOT_INFERENCE_URL" to models.address, "AZURPILOT_INFERENCE_TOKEN" to models.token))
    }.start()
    try {
        check(child.waitFor(90, TimeUnit.SECONDS)) { "AP client timed out" }
        val text = output.readText()
        check(child.exitValue() == 0) { text.takeLast(8000) }
        return text
    } finally { if (child.isAlive) child.destroyForcibly() }
}
