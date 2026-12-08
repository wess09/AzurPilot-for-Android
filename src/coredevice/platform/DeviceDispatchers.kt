package com.azurpilot.ghio

/** 底层阻塞 I/O 使用专用调度器。 / Low-level blocking I/O uses the I/O dispatcher. */
object AppDispatchers {
    val IO = kotlinx.coroutines.Dispatchers.IO
    val Default = kotlinx.coroutines.Dispatchers.Default
}
