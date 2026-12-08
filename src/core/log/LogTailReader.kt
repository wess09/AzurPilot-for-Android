package com.azurpilot.ghio.core.log

import java.io.File
import java.io.RandomAccessFile

/**
 * 尾部定长窗口分页读取大日志文件，防止全量读入导致 OOM。
 *
 * Fixed-window tail reader for paging large log files backward without loading them whole.
 */
object LogTailReader {
    const val CHUNK_BYTES = 512 * 1024

    data class Chunk(val text: String, val fromOffset: Long, val hasMore: Boolean)

    fun readTail(file: File): Chunk = readChunk(file, file.length())

    fun readChunk(file: File, endExclusive: Long): Chunk = RandomAccessFile(file, "r").use { raf ->
        val end = minOf(endExclusive, raf.length())
        val start = maxOf(0L, end - CHUNK_BYTES)
        raf.seek(start)
        val bytes = ByteArray((end - start).toInt())
        raf.readFully(bytes)
        val body = if (start > 0) {
            val newline = bytes.indexOf('\n'.code.toByte())
            if (newline in 0 until bytes.size - 1) bytes.copyOfRange(newline + 1, bytes.size) else ByteArray(0)
        } else bytes
        Chunk(text = String(body, Charsets.UTF_8), fromOffset = start, hasMore = start > 0)
    }
}
