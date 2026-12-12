package com.azurpilot.ghio.core.config

import kotlinx.serialization.json.*

/**
 * 规整外部（尤其桌面端）导出的 AzurPilot JSON 配置，并生成分批 `config.patch` 列表。
 *
 * Sanitizes external AzurPilot JSON configurations against `schema.get` rules, strips options
 * unsupported on mobile Android, and chunks valid changes into bounded `config.patch` batches.
 */
object AzurPilotConfigImport {
    private const val MAX_CHANGES = 200
    private val DATETIME_PATTERN = Regex("""^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2}:\d{2})(?:\.\d+)?.*$""")
    private val READ_ONLY_DISPLAY = setOf("hide", "disabled", "readonly")
    private val READ_ONLY_TYPES = setOf("storage", "stored", "state", "lock")

    /** 手机端（本机 Android 运行时）不支持的配置组（位于 Alas 任务下）。 */
    private val MOBILE_UNSUPPORTED_ALAS_GROUPS = setOf("EmulatorInfo")

    /** 手机端（本机 Android 运行时）不支持的模拟器字段（位于 Alas.Emulator 下）。 */
    private val MOBILE_UNSUPPORTED_EMULATOR_FIELDS = setOf(
        "Serial",
        "ScreenshotMethod",
        "ControlMethod",
        "AdbRestart",
    )

    data class SanitizeResult(
        val content: String,
        val removedUnsupportedCount: Int,
    )

    data class PatchPlan(
        val batches: List<JsonArray>,
        val removedUnsupportedCount: Int,
    )

    /** 对导入配置全量规整：规范日期、钳位数字区间、修正类型与多选项，并移除未知或手机端不支持的配置。 */
    fun sanitizeContent(
        content: String,
        schemaArgs: JsonObject,
        stripMobileUnsupported: Boolean = true,
    ): String = sanitizeWithReport(content, schemaArgs, stripMobileUnsupported).content

    /** 对导入配置全量规整并返回被移除的不支持配置项数量。 */
    fun sanitizeWithReport(
        content: String,
        schemaArgs: JsonObject,
        stripMobileUnsupported: Boolean = true,
    ): SanitizeResult {
        val root = extractRootConfig(content)
        var removedCount = 0

        val sanitized = buildJsonObject {
            root.forEach { (taskName, taskNode) ->
                val schemaTask = schemaArgs[taskName] as? JsonObject
                if (taskNode !is JsonObject || schemaTask == null) {
                    removedCount += countLeafEntries(taskNode)
                    return@forEach
                }
                val cleanedTask = buildJsonObject {
                    taskNode.forEach { (groupName, groupNode) ->
                        if (stripMobileUnsupported && taskName == "Alas" && groupName in MOBILE_UNSUPPORTED_ALAS_GROUPS) {
                            removedCount += countLeafEntries(groupNode)
                            return@forEach
                        }
                        val schemaGroup = schemaTask[groupName] as? JsonObject
                        if (groupNode !is JsonObject || schemaGroup == null) {
                            removedCount += countLeafEntries(groupNode)
                            return@forEach
                        }
                        val cleanedGroup = buildJsonObject {
                            groupNode.forEach { (argName, rawValue) ->
                                if (stripMobileUnsupported &&
                                    taskName == "Alas" &&
                                    groupName == "Emulator" &&
                                    argName in MOBILE_UNSUPPORTED_EMULATOR_FIELDS
                                ) {
                                    removedCount += 1
                                    return@forEach
                                }
                                val field = schemaGroup[argName] as? JsonObject
                                if (field == null) {
                                    removedCount += 1
                                    return@forEach
                                }
                                put(argName, sanitize(rawValue, field))
                            }
                        }
                        if (cleanedGroup.isNotEmpty()) {
                            put(groupName, cleanedGroup)
                        }
                    }
                }
                if (cleanedTask.isNotEmpty() || taskName == "Alas") {
                    put(taskName, cleanedTask)
                }
            }
        }
        return SanitizeResult(
            content = sanitized.toString(),
            removedUnsupportedCount = removedCount,
        )
    }

    /** 按 schema 字段契约规整单个配置值。 / Sanitizes a single argument value against a schema field spec. */
    fun sanitize(raw: JsonElement, field: JsonObject): JsonElement {
        val type = (field["type"] as? JsonPrimitive)?.contentOrNull.orEmpty()
        val valueType = (field["valuetype"] as? JsonPrimitive)?.contentOrNull ?: type
        val defaultVal = field["value"]
        val validateEl = field["validate"]
        val isNull = raw is JsonNull

        // 1. Datetime normalization (strip ISO 'T', microseconds, TZ suffix)
        val isDatetime = type == "datetime" ||
            (validateEl as? JsonPrimitive)?.contentOrNull == "datetime" ||
            (defaultVal is JsonPrimitive && defaultVal.isString && DATETIME_PATTERN.matches(defaultVal.content.trim()))
        if (isDatetime) {
            if (isNull) return defaultVal ?: JsonPrimitive("")
            val str = (raw as? JsonPrimitive)?.contentOrNull?.trim().orEmpty()
            val match = DATETIME_PATTERN.matchEntire(str)
            return if (match != null) {
                val (date, time) = match.destructured
                JsonPrimitive("$date $time")
            } else {
                defaultVal ?: JsonPrimitive(str)
            }
        }

        // 2. Multiselect option filtering & deduplication
        // 选项可能是 {"value":..,"label":..} 对象，统一取其 value 参与匹配，避免被误重置为默认值。
        val options = (field["option"] as? JsonArray)?.map { opt ->
            (opt as? JsonObject)?.get("value") ?: opt
        }
        if (type == "multiselect" && options != null) {
            val list = (raw as? JsonArray) ?: return (defaultVal ?: JsonArray(emptyList()))
            val allowed = LinkedHashSet<JsonElement>()
            for (item in list) {
                val matched = options.firstOrNull { sameJsonValue(it, item) } ?: continue
                allowed.add(matched)
            }
            return JsonArray(allowed.toList())
        }

        // 3. Discrete option matching
        if (options != null) {
            if (isNull) return defaultVal ?: options.firstOrNull() ?: raw
            options.firstOrNull { sameJsonValue(it, raw) }?.let { return it }
            val rawStr = (raw as? JsonPrimitive)?.contentOrNull
            if (rawStr != null) {
                options.firstOrNull { (it as? JsonPrimitive)?.contentOrNull == rawStr }?.let { return it }
            }
            return defaultVal ?: raw
        }

        // 4. Boolean coercion
        val expectsBool = type == "checkbox" || (defaultVal is JsonPrimitive && defaultVal.booleanOrNull != null)
        if (expectsBool) {
            if (isNull) return defaultVal ?: JsonPrimitive(false)
            val parsed = parseBoolean(raw)
            return JsonPrimitive(parsed ?: (defaultVal as? JsonPrimitive)?.booleanOrNull ?: false)
        }

        // 5. Numeric coercion + range clamp
        val expectsInt = valueType == "int" || (defaultVal is JsonPrimitive && !defaultVal.isString && defaultVal.longOrNull != null && defaultVal.content.indexOf('.') < 0)
        val expectsFloat = valueType in setOf("float", "number") || (!expectsInt && defaultVal is JsonPrimitive && !defaultVal.isString && defaultVal.doubleOrNull != null)
        if (expectsInt || expectsFloat) {
            if (isNull) return defaultVal ?: JsonPrimitive(0)
            val number = parseNumber(raw) ?: return defaultVal ?: raw
            val (minBound, maxBound) = numericBounds(field)
            val clamped = number.let { v ->
                var out = v
                if (minBound != null && out < minBound) out = minBound
                if (maxBound != null && out > maxBound) out = maxBound
                out
            }
            return if (expectsInt) JsonPrimitive(clamped.toLong()) else JsonPrimitive(clamped)
        }

        // 6. String normalization
        val expectsString = valueType == "str" ||
            (defaultVal is JsonPrimitive && defaultVal.isString) ||
            type in setOf("input", "textarea", "select")
        if (expectsString) {
            if (isNull) return defaultVal ?: JsonPrimitive("")
            val prim = raw as? JsonPrimitive ?: return defaultVal ?: JsonPrimitive("")
            return JsonPrimitive(prim.content)
        }

        return raw
    }

    /** 将导入 JSON 转换为按任务分组、每批至多 200 项的 `config.patch` 变更数组。 / Converts imported JSON into chunked patch arrays. */
    fun buildPatchBatches(
        importedContent: String,
        schemaArgs: JsonObject,
        currentValues: JsonObject? = null,
        stripMobileUnsupported: Boolean = true,
    ): List<JsonArray> = buildPatchPlan(
        importedContent = importedContent,
        schemaArgs = schemaArgs,
        currentValues = currentValues,
        stripMobileUnsupported = stripMobileUnsupported,
    ).batches

    /** 生成分批 `config.patch` 计划，并统计被移除的不支持字段数量。 */
    fun buildPatchPlan(
        importedContent: String,
        schemaArgs: JsonObject,
        currentValues: JsonObject? = null,
        stripMobileUnsupported: Boolean = true,
    ): PatchPlan {
        val report = sanitizeWithReport(importedContent, schemaArgs, stripMobileUnsupported)
        val cleaned = Json.parseToJsonElement(report.content).jsonObject
        val batches = mutableListOf<JsonArray>()
        val currentBatch = mutableListOf<JsonObject>()

        fun flush() {
            if (currentBatch.isNotEmpty()) {
                batches += JsonArray(currentBatch.toList())
                currentBatch.clear()
            }
        }

        cleaned.forEach { (taskName, taskNode) ->
            val taskObj = taskNode as? JsonObject ?: return@forEach
            val schemaTask = schemaArgs[taskName] as? JsonObject ?: return@forEach
            val currentTask = currentValues?.get(taskName) as? JsonObject
            val groupChanges = mutableListOf<JsonObject>()
            taskObj.forEach { (groupName, groupNode) ->
                val groupObj = groupNode as? JsonObject ?: return@forEach
                val schemaGroup = schemaTask[groupName] as? JsonObject ?: return@forEach
                val currentGroup = currentTask?.get(groupName) as? JsonObject
                groupObj.forEach { (argName, value) ->
                    val field = schemaGroup[argName] as? JsonObject ?: return@forEach
                    val display = (field["display"] as? JsonPrimitive)?.contentOrNull.orEmpty()
                    val type = (field["type"] as? JsonPrimitive)?.contentOrNull.orEmpty()
                    if (display in READ_ONLY_DISPLAY || type in READ_ONLY_TYPES) return@forEach
                    val existing = currentGroup?.get(argName)
                    if (existing != null && sameJsonValue(existing, value)) return@forEach
                    groupChanges += buildJsonObject {
                        put("path", "$taskName.$groupName.$argName")
                        put("value", value)
                    }
                }
            }
            if (groupChanges.isEmpty()) return@forEach
            if (groupChanges.size > MAX_CHANGES) {
                flush()
                groupChanges.chunked(MAX_CHANGES).forEach { chunk -> batches += JsonArray(chunk) }
            } else {
                if (currentBatch.size + groupChanges.size > MAX_CHANGES) flush()
                currentBatch += groupChanges
            }
        }
        flush()
        return PatchPlan(
            batches = batches,
            removedUnsupportedCount = report.removedUnsupportedCount,
        )
    }

    private fun extractRootConfig(content: String): JsonObject {
        val parsed = Json.parseToJsonElement(content)
        val rawObj = parsed as? JsonObject ?: throw IllegalArgumentException("配置文件根节点必须是 JSON 对象")
        val root = (rawObj["values"] as? JsonObject)?.takeIf { it["Alas"] is JsonObject } ?: rawObj
        require(root["Alas"] is JsonObject) { "配置文件缺少 Alas 段" }
        return root
    }

    private fun countLeafEntries(element: JsonElement): Int = when (element) {
        is JsonObject -> if (element.isEmpty()) 1 else element.values.sumOf { countLeafEntries(it) }
        else -> 1
    }

    private fun numericBounds(field: JsonObject): Pair<Double?, Double?> {
        val validateArr = field["validate"] as? JsonArray
        if (validateArr != null && validateArr.size >= 2) {
            return (validateArr[0] as? JsonPrimitive)?.doubleOrNull to (validateArr[1] as? JsonPrimitive)?.doubleOrNull
        }
        return (field["min"] as? JsonPrimitive)?.doubleOrNull to (field["max"] as? JsonPrimitive)?.doubleOrNull
    }

    private fun parseNumber(raw: JsonElement): Double? {
        val prim = raw as? JsonPrimitive ?: return null
        return if (prim.isString) prim.content.trim().toDoubleOrNull() else prim.doubleOrNull
    }

    private fun parseBoolean(raw: JsonElement): Boolean? {
        val prim = raw as? JsonPrimitive ?: return null
        if (!prim.isString) return prim.booleanOrNull ?: prim.longOrNull?.let { it != 0L }
        return when (prim.content.trim().lowercase()) {
            "true", "1", "yes", "on" -> true
            "false", "0", "no", "off" -> false
            else -> null
        }
    }

    private fun sameJsonValue(a: JsonElement, b: JsonElement): Boolean = when {
        a is JsonPrimitive && b is JsonPrimitive -> {
            val ab = a.booleanOrNull; val bb = b.booleanOrNull
            val an = if (!a.isString && ab == null) a.doubleOrNull else null
            val bn = if (!b.isString && bb == null) b.doubleOrNull else null
            when {
                ab != null && bb != null -> ab == bb
                an != null && bn != null -> an == bn
                else -> a.isString == b.isString && a.content == b.content
            }
        }
        else -> a == b
    }
}
