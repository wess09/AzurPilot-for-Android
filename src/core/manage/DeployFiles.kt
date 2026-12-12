package com.azurpilot.ghio.core.manage

import java.io.File

internal object DeployFiles {
    const val TEMPLATE = "deploy.template-linux.yaml"

    // The config directory bind hides the image template. AP rewrites deploy.yaml
    // from this file on every transaction, even when only Run changes.
    fun template(root: File, seed: File): File {
        val upstream = File(root, "opt/azurpilot/config/$TEMPLATE")
        return listOf(upstream, seed).firstOrNull { file ->
            file.isFile && file.readText().let { text ->
                listOf("Run", "WebuiHost", "WebuiPort", "Password", "EnableRemoteAccess", "RemoteAccessMode")
                    .all { key -> Regex("""(?m)^[ \t]*$key:""").containsMatchIn(text) }
            }
        } ?: error("Runtime 缺少有效的部署配置模板")
    }

    fun setOption(lines: MutableList<String>, section: String, key: String, value: String) {
        val index = lines.indexOfFirst { it.trimStart().startsWith("$key:") }
        if (index >= 0) {
            val indent = lines[index].takeWhile { it.isWhitespace() }
            lines[index] = "$indent$key: $value"
            return
        }
        var group = lines.indexOfFirst { it.trim() == "$section:" }
        if (group < 0) {
            group = lines.indexOfFirst { it.trim() == "Deploy:" } + 1
            check(group > 0) { "deploy.yaml 缺少 Deploy 节点" }
            lines.add(group, "  $section:")
        }
        lines.add(group + 1, "    $key: $value")
    }

    fun configureAccess(lines: MutableList<String>, lan: Boolean) {
        fun value(key: String) = lines.firstOrNull { it.trimStart().startsWith("$key:") }
            ?.substringAfter(':')?.trim()?.trim('\'', '"').orEmpty()
        setOption(lines, "Webui", "WebuiHost", if (lan) "0.0.0.0" else "127.0.0.1")
        setOption(lines, "RemoteAccess", "RemoteAccessMode", "cloudflare")
        if (lan || value("EnableRemoteAccess").equals("true", ignoreCase = true)) {
            val password = value("Password")
            if (password.isBlank() || password.lowercase() in setOf("null", "false", "0", "~")) {
                val generated = java.util.UUID.randomUUID().toString().replace("-", "")
                setOption(lines, "Webui", "Password", generated)
            }
        }
    }

    fun webuiPort(text: String): Int {
        val value = Regex("""(?m)^[ \t]*WebuiPort:[ \t]*([0-9]+)[ \t]*$""")
            .find(text)?.groupValues?.get(1) ?: return 25548
        return value.toIntOrNull()?.takeIf { it in 1..65535 } ?: error("WebUI 端口无效")
    }

    fun initialText(raw: String, seed: File): String {
        // After an empty write the old launcher could append only these four keys.
        val hostKeys = setOf("Repository", "Branch", "UseMirrorChyan", "MirrorChyanCdk")
        val onlyHostOptions = raw.lineSequence().map { it.trim() }
            .filter { it.isNotEmpty() && !it.startsWith("#") }
            .all { it in setOf("Deploy:", "Git:") || it.substringBefore(':') in hostKeys }
        return if (onlyHostOptions) seed.readText() else raw
    }
}
