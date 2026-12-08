package com.azurpilot.ghio.core.runtime

import com.sun.net.httpserver.HttpServer
import java.io.File
import java.net.InetSocketAddress
import java.net.URI
import java.nio.file.Files
import kotlin.test.*
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.first

/** 真正拉起子进程验证就绪、回收和有界重试。 / Uses real subprocesses to verify readiness, cleanup, and bounded retry. */
class RuntimeProcessTest {
    private fun command(vararg arguments: String): List<String> {
        val executable = if (System.getProperty("os.name").lowercase().contains("win")) "bin/java.exe" else "bin/java"
        return listOf(
            File(System.getProperty("java.home"), executable).path, "-cp", System.getProperty("test.runtime.classpath"),
            RuntimeChild::class.java.name, *arguments,
        )
    }
    @Test fun `ready requires HTTP health and stop delivers EOF`(): Unit = runBlocking {
        val directory = Files.createTempDirectory("runtime-process").toFile()
        val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0)
        server.createContext("/healthz") { it.sendResponseHeaders(200, -1); it.close() }; server.start()
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        val runtime = RuntimeProcess(scope)
        try {
            runtime.start(LaunchSpec(command(directory.path), directory, emptyMap(), URI("http://127.0.0.1:${server.address.port}/healthz"), directory.resolve("host.log"), 5000))
            assertEquals(RuntimeState.Ready, runtime.state.value)
            withTimeout(5000) { while (!directory.resolve("started").exists()) delay(20) }
            runtime.stop()
            assertEquals(RuntimeState.Stopped, runtime.state.value)
            assertEquals("eof", directory.resolve("stopped").readText())
        } finally { runtime.stop(); scope.cancel(); server.stop(0); directory.deleteRecursively() }
    }
    @Test fun `crash retry terminates instead of looping indefinitely`(): Unit = runBlocking {
        val directory = Files.createTempDirectory("runtime-failed").toFile()
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        val runtime = RuntimeProcess(scope)
        try {
            assertFails { withTimeout(15_000) { runtime.start(LaunchSpec(command(directory.path, "crash"), directory,
                emptyMap(), URI("http://127.0.0.1:1/healthz"), directory.resolve("host.log"), 1000)) } }
            assertIs<RuntimeState.Failed>(runtime.state.value)
            assertEquals(3, directory.resolve("attempts").readLines().size)
        } finally { runtime.stop(); scope.cancel(); directory.deleteRecursively() }
    }
}
object RuntimeChild {
    @JvmStatic fun main(arguments: Array<String>) {
        val directory = File(arguments[0]); directory.resolve("attempts").appendText("start\n")
        if (arguments.getOrNull(1) == "crash") return
        directory.resolve("started").writeText("ready")
        while (System.`in`.read() != -1) { }
        directory.resolve("stopped").writeText("eof")
    }
}
