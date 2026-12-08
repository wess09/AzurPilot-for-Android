package com.azurpilot.ghio.coreml

/** 唯一推理引擎的 JNI 契约；句柄由模型服务持有。 / JNI contract for the sole inference engine; the model service owns handles. */
internal object MnnNative {
    init { System.loadLibrary("ocrmnn") }
    @JvmStatic external fun create(path: String, threads: Int): Long
    @JvmStatic external fun createWithConfig(path: String, threads: Int, precision: Int, power: Int, memory: Int): Long
    @JvmStatic external fun version(): String
    @JvmStatic external fun run(handle: Long, shape: IntArray, values: FloatArray): FloatArray
    @JvmStatic external fun shape(handle: Long): IntArray
    @JvmStatic external fun close(handle: Long)
}
