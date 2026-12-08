package com.azurpilot.ghio.core.config

import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class AzurPilotConfigImportTest {
    private val schemaArgs = buildJsonObject {
        put("Alas", buildJsonObject {
            put("Emulator", buildJsonObject {
                put("ControlMethod", buildJsonObject { put("type", "select"); put("value", "azurpilot_android") })
                put("Serial", buildJsonObject { put("type", "input"); put("value", "azurpilot-android") })
                put("ScreenshotInterval", buildJsonObject {
                    put("type", "input"); put("valuetype", "float"); put("value", 0.5)
                    put("validate", buildJsonArray { add(0.1); add(3.0) })
                })
            })
            put("Emotion", buildJsonObject {
                put("Fleet1Value", buildJsonObject {
                    put("type", "input"); put("valuetype", "int"); put("value", 120)
                    put("validate", buildJsonArray { add(0); add(150) })
                })
                put("Fleet1Recover", buildJsonObject {
                    put("type", "select"); put("value", "not_in_morale")
                    put("option", buildJsonArray { add("not_in_morale"); add("morale"); add("dorm") })
                })
            })
        })
        put("Main", buildJsonObject {
            put("Scheduler", buildJsonObject {
                put("Enable", buildJsonObject { put("type", "checkbox"); put("value", false) })
                put("NextRun", buildJsonObject { put("type", "datetime"); put("value", "2020-01-01 00:00:00") })
            })
        })
    }

    @Test
    fun sanitizesDatetimeBoundsTypesAndPreservesAndroidEmulator() {
        val raw = """
            {
              "Alas": {
                "Emulator": {
                  "ControlMethod": "adb",
                  "Serial": "127.0.0.1:5555",
                  "ScreenshotInterval": "9.5"
                },
                "Emotion": {
                  "Fleet1Value": -1,
                  "Fleet1Recover": "invalid_choice"
                }
              },
              "Main": {
                "Scheduler": {
                  "Enable": "true",
                  "NextRun": "2026-12-06T01:23:45.123456Z"
                }
              }
            }
        """.trimIndent()

        val sanitized = Json.parseToJsonElement(
            AzurPilotConfigImport.sanitizeContent(raw, schemaArgs),
        ).jsonObject

        val emulator = sanitized.getValue("Alas").jsonObject.getValue("Emulator").jsonObject
        assertEquals("azurpilot_android", emulator.getValue("ControlMethod").jsonPrimitive.content)
        assertEquals("azurpilot-android", emulator.getValue("Serial").jsonPrimitive.content)
        assertEquals(3.0, emulator.getValue("ScreenshotInterval").jsonPrimitive.double, 0.0001)

        val emotion = sanitized.getValue("Alas").jsonObject.getValue("Emotion").jsonObject
        assertEquals(0L, emotion.getValue("Fleet1Value").jsonPrimitive.long)
        assertEquals("not_in_morale", emotion.getValue("Fleet1Recover").jsonPrimitive.content)

        val scheduler = sanitized.getValue("Main").jsonObject.getValue("Scheduler").jsonObject
        assertEquals(true, scheduler.getValue("Enable").jsonPrimitive.boolean)
        assertEquals("2026-12-06 01:23:45", scheduler.getValue("NextRun").jsonPrimitive.content)
    }

    @Test
    fun buildsPatchBatchesSkippingUnchangedValues() {
        val imported = """
            {
              "Alas": {
                "Emotion": { "Fleet1Value": 120, "Fleet1Recover": "morale" }
              },
              "Main": {
                "Scheduler": { "Enable": "1", "NextRun": "2026-12-06T12:00:00.999" }
              }
            }
        """.trimIndent()
        val current = buildJsonObject {
            put("Alas", buildJsonObject {
                put("Emotion", buildJsonObject {
                    put("Fleet1Value", 120)
                    put("Fleet1Recover", "not_in_morale")
                })
            })
        }

        val batches = AzurPilotConfigImport.buildPatchBatches(imported, schemaArgs, current)
        val changes = batches.flatMap { it.map { el -> el.jsonObject } }
        val byPath = changes.associate { it.getValue("path").jsonPrimitive.content to it.getValue("value") }

        assertFalse(byPath.containsKey("Alas.Emotion.Fleet1Value"))
        assertEquals("morale", byPath.getValue("Alas.Emotion.Fleet1Recover").jsonPrimitive.content)
        assertEquals(true, byPath.getValue("Main.Scheduler.Enable").jsonPrimitive.boolean)
        assertEquals("2026-12-06 12:00:00", byPath.getValue("Main.Scheduler.NextRun").jsonPrimitive.content)
    }
}
