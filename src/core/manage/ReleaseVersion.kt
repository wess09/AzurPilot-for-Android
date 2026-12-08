package com.azurpilot.ghio.core.manage

/** 按 SemVer 比较 APK 版本，未知格式交由 APK 安装校验拒绝。 / Compares APK SemVer versions without lexical ordering. */
internal fun appVersionNewer(candidate: String, installed: String): Boolean {
    val pattern = Regex("v?(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)(?:-([0-9A-Za-z.-]+))?(?:\\+[0-9A-Za-z.-]+)?")
    val next = pattern.matchEntire(candidate)?.groupValues ?: return false
    val current = pattern.matchEntire(installed)?.groupValues ?: return false
    for (index in 1..3) {
        val comparison = next[index].toBigInteger().compareTo(current[index].toBigInteger())
        if (comparison != 0) return comparison > 0
    }
    if (next[4] == current[4]) return false
    if (next[4].isEmpty()) return true
    if (current[4].isEmpty()) return false
    val left = next[4].split('.')
    val right = current[4].split('.')
    for (index in 0 until minOf(left.size, right.size)) {
        val a = left[index].toBigIntegerOrNull()
        val b = right[index].toBigIntegerOrNull()
        val comparison = when {
            a != null && b != null -> a.compareTo(b)
            a != null -> -1
            b != null -> 1
            else -> left[index].compareTo(right[index])
        }
        if (comparison != 0) return comparison > 0
    }
    return left.size > right.size
}
