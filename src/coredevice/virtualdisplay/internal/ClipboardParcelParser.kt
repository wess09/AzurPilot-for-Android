package com.azurpilot.ghio.coredevice.virtualdisplay.internal

import java.io.ByteArrayOutputStream

/**
 * 从 `cmd clipboard` 或 `service call clipboard` 的文本/Parcel 转储中提取 Base64 装备码。
 *
 * Extracts a Base64 equipment code from `cmd clipboard` or `service call clipboard` output.
 */
internal object ClipboardParcelParser {
    private val EQUIPMENT_CODE_PATTERN = Regex("[A-Za-z0-9+/]+={0,2}")
    private val HEX_WORD_REGEX = Regex("\\b[0-9a-fA-F]{8}\\b")

    fun isValidEquipmentCode(code: String, maxLength: Int = 4096): Boolean =
        code.length in 16..maxLength && code.length % 4 == 0 && EQUIPMENT_CODE_PATTERN.matches(code)

    fun extractCodeFromText(text: String, maxLength: Int = 4096): String? {
        for (rawLine in text.lineSequence().toList().asReversed()) {
            var line = rawLine.trim().trim('\'', '"')
            if (line.isEmpty()) continue
            val lower = line.lowercase()
            if ("not found" in lower || "unknown command" in lower ||
                "no shell command implementation" in lower || "no primary clip" in lower ||
                "exception" in lower || "error:" in lower
            ) {
                continue
            }
            for (prefix in arrayOf("text:", "clipboard text:")) {
                if (lower.startsWith(prefix)) {
                    line = line.substring(prefix.length).trim().trim('\'', '"')
                    break
                }
            }
            if (line.startsWith("ClipData") && ':' in line) {
                line = line.substringAfterLast(':').trim().trim('\'', '"')
            }
            if (isValidEquipmentCode(line, maxLength)) return line
            for (match in EQUIPMENT_CODE_PATTERN.findAll(line)) {
                val body = match.value.trim('=')
                if (body.length < 12) continue
                val padding = "=".repeat((4 - body.length % 4) % 4)
                val padded = body + padding
                if (isValidEquipmentCode(padded, maxLength)) return padded
            }
        }
        return null
    }

    fun extractFromClipboardOutput(output: String, maxLength: Int = 4096): String? {
        val bytes = ByteArrayOutputStream()
        for (rawLine in output.lineSequence()) {
            var line = rawLine.trim()
            line = when {
                line.startsWith("0x") && ':' in line -> line.substringAfter(':')
                "Parcel(" in line -> line.substringAfter("Parcel(")
                else -> continue
            }
            line = line.substringBefore('\'')
            for (match in HEX_WORD_REGEX.findAll(line)) {
                val word = match.value.toLong(16)
                bytes.write((word and 0xFFL).toInt())
                bytes.write(((word shr 8) and 0xFFL).toInt())
                bytes.write(((word shr 16) and 0xFFL).toInt())
                bytes.write(((word shr 24) and 0xFFL).toInt())
            }
        }
        val rawBytes = bytes.toByteArray()
        if (rawBytes.isNotEmpty()) {
            for (charset in arrayOf(Charsets.UTF_8, Charsets.UTF_16LE)) {
                val decoded = String(rawBytes, charset).replace('\u0000', '\n')
                extractCodeFromText(decoded, maxLength)?.let { return it }
            }
        }
        return extractCodeFromText(output, maxLength)
    }
}
