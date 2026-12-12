package com.azurpilot.ghio.core.config

import kotlinx.serialization.json.*
import org.junit.Assert.*
import org.junit.Test

class AzurPilotConfigImportTest {
    private val schemaArgs = buildJsonObject {
        put("Alas", buildJsonObject {
            put("Emulator", buildJsonObject {
                put("ControlMethod", buildJsonObject { put("type", "select"); put("value", "azurpilot_android") })
                put("ScreenshotMethod", buildJsonObject { put("type", "select"); put("value", "azurpilot_android") })
                put("Serial", buildJsonObject { put("type", "input"); put("value", "azurpilot_android") })
                put("AdbRestart", buildJsonObject { put("type", "checkbox"); put("value", false) })
                put("PackageName", buildJsonObject {
                    put("type", "select"); put("value", "com.bilibili.azurlane")
                    put("option", buildJsonArray { add("com.bilibili.azurlane"); add("com.YoStarJP.AzurLane") })
                })
                put("ScreenshotInterval", buildJsonObject {
                    put("type", "input"); put("valuetype", "float"); put("value", 0.5)
                    put("validate", buildJsonArray { add(0.1); add(3.0) })
                })
            })
            put("EmulatorInfo", buildJsonObject {
                put("Emulator", buildJsonObject { put("type", "select"); put("value", "MuMuPlayer12") })
                put("Path", buildJsonObject { put("type", "input"); put("value", "") })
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
    fun stripsMobileUnsupportedAndSanitizesDatetimeBoundsAndTypes() {
        val raw = """
            {
              "Alas": {
                "Emulator": {
                  "ControlMethod": "nemu_ipc",
                  "ScreenshotMethod": "DroidCast",
                  "Serial": "127.0.0.1:16384",
                  "AdbRestart": true,
                  "PackageName": "com.YoStarJP.AzurLane",
                  "ScreenshotInterval": "9.5",
                  "DesktopOnlyFlag": "foo"
                },
                "EmulatorInfo": {
                  "Emulator": "MuMuPlayer12",
                  "Path": "C:\\Program Files\\MuMu\\nx_main.exe"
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
              },
              "DesktopOnlyTask": {
                "General": {
                  "Foo": "bar"
                }
              }
            }
        """.trimIndent()

        val report = AzurPilotConfigImport.sanitizeWithReport(raw, schemaArgs, stripMobileUnsupported = true)
        val sanitized = Json.parseToJsonElement(report.content).jsonObject

        val alas = sanitized.getValue("Alas").jsonObject
        assertFalse(alas.containsKey("EmulatorInfo"))
        assertFalse(sanitized.containsKey("DesktopOnlyTask"))

        val emulator = alas.getValue("Emulator").jsonObject
        assertFalse(emulator.containsKey("ControlMethod"))
        assertFalse(emulator.containsKey("ScreenshotMethod"))
        assertFalse(emulator.containsKey("Serial"))
        assertFalse(emulator.containsKey("AdbRestart"))
        assertFalse(emulator.containsKey("DesktopOnlyFlag"))
        assertEquals("com.YoStarJP.AzurLane", emulator.getValue("PackageName").jsonPrimitive.content)
        assertEquals(3.0, emulator.getValue("ScreenshotInterval").jsonPrimitive.double, 0.0001)

        val emotion = alas.getValue("Emotion").jsonObject
        assertEquals(0L, emotion.getValue("Fleet1Value").jsonPrimitive.long)
        assertEquals("not_in_morale", emotion.getValue("Fleet1Recover").jsonPrimitive.content)

        val scheduler = sanitized.getValue("Main").jsonObject.getValue("Scheduler").jsonObject
        assertEquals(true, scheduler.getValue("Enable").jsonPrimitive.boolean)
        assertEquals("2026-12-06 01:23:45", scheduler.getValue("NextRun").jsonPrimitive.content)

        // 4 Emulator fields + 1 DesktopOnlyFlag + 2 EmulatorInfo fields + 1 DesktopOnlyTask leaf = 8
        assertEquals(8, report.removedUnsupportedCount)
    }

    @Test
    fun buildsPatchPlanUnwrappingValuesAndSkippingUnsupportedAndUnchanged() {
        val imported = """
            {
              "values": {
                "Alas": {
                  "Emulator": {
                    "ControlMethod": "adb",
                    "ScreenshotMethod": "adb",
                    "Serial": "127.0.0.1:5555",
                    "AdbRestart": true,
                    "PackageName": "com.bilibili.azurlane"
                  },
                  "EmulatorInfo": {
                    "Emulator": "MuMuPlayer12"
                  },
                  "Emotion": { "Fleet1Value": 120, "Fleet1Recover": "morale" }
                },
                "Main": {
                  "Scheduler": { "Enable": "1", "NextRun": "2026-12-06T12:00:00.999" }
                }
              }
            }
        """.trimIndent()
        val current = buildJsonObject {
            put("Alas", buildJsonObject {
                put("Emulator", buildJsonObject {
                    put("PackageName", "com.bilibili.azurlane")
                })
                put("Emotion", buildJsonObject {
                    put("Fleet1Value", 120)
                    put("Fleet1Recover", "not_in_morale")
                })
            })
        }

        val plan = AzurPilotConfigImport.buildPatchPlan(imported, schemaArgs, current, stripMobileUnsupported = true)
        val changes = plan.batches.flatMap { it.map { el -> el.jsonObject } }
        val byPath = changes.associate { it.getValue("path").jsonPrimitive.content to it.getValue("value") }

        assertFalse(byPath.containsKey("Alas.Emulator.ControlMethod"))
        assertFalse(byPath.containsKey("Alas.Emulator.ScreenshotMethod"))
        assertFalse(byPath.containsKey("Alas.Emulator.Serial"))
        assertFalse(byPath.containsKey("Alas.Emulator.AdbRestart"))
        assertFalse(byPath.containsKey("Alas.Emulator.PackageName"))
        assertFalse(byPath.containsKey("Alas.EmulatorInfo.Emulator"))
        assertFalse(byPath.containsKey("Alas.Emotion.Fleet1Value"))
        assertEquals("morale", byPath.getValue("Alas.Emotion.Fleet1Recover").jsonPrimitive.content)
        assertEquals(true, byPath.getValue("Main.Scheduler.Enable").jsonPrimitive.boolean)
        assertEquals("2026-12-06 12:00:00", byPath.getValue("Main.Scheduler.NextRun").jsonPrimitive.content)
        assertEquals(5, plan.removedUnsupportedCount)
    }

    @Test
    fun matchesOptionsDeclaredAsValueLabelObjects() {
        val field = buildJsonObject {
            put("type", "select"); put("value", "a")
            put("option", buildJsonArray {
                add(buildJsonObject { put("value", "a"); put("label", "A") })
                add(buildJsonObject { put("value", "b"); put("label", "B") })
            })
        }
        assertEquals("b", AzurPilotConfigImport.sanitize(JsonPrimitive("b"), field).jsonPrimitive.content)
        assertEquals("a", AzurPilotConfigImport.sanitize(JsonPrimitive("zzz"), field).jsonPrimitive.content)
    }

    @Test
    fun preservesEmulatorFieldsWhenStripMobileUnsupportedIsFalse() {
        val raw = """
            {
              "Alas": {
                "Emulator": {
                  "ControlMethod": "adb",
                  "Serial": "127.0.0.1:5555"
                },
                "EmulatorInfo": {
                  "Emulator": "MuMuPlayer12"
                }
              }
            }
        """.trimIndent()
        val sanitized = Json.parseToJsonElement(
            AzurPilotConfigImport.sanitizeContent(raw, schemaArgs, stripMobileUnsupported = false),
        ).jsonObject
        val alas = sanitized.getValue("Alas").jsonObject
        assertTrue(alas.containsKey("EmulatorInfo"))
        assertEquals("adb", alas.getValue("Emulator").jsonObject.getValue("ControlMethod").jsonPrimitive.content)
        assertEquals("127.0.0.1:5555", alas.getValue("Emulator").jsonObject.getValue("Serial").jsonPrimitive.content)
    }
}
