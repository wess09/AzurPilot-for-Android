package com.azurpilot.ghio.core.manage

/**
 * 对比运行时版本与上游提交，区分纯源码热更（commitOnly）与需要重装的完整 Runtime 更新。
 *
 * Compares installed vs latest runtime versions to separate source-only updates (preferring
 * local git hot update) from full rootfs updates (`uv.lock` / build-input changes).
 */
data class RuntimeUpdateCheck(
    val checking: Boolean = false,
    val checked: Boolean = false,
    val latestVersion: String? = null,
    val error: String? = null,
    val installedVersion: String? = null,
    val deployedVersion: String? = installedVersion,
) {
    val available: Boolean
        get() = checked && error == null && runtimeUpdateNeeded(installedVersion, latestVersion, deployedVersion)

    val commitOnly: Boolean
        get() = available && installedVersion != null && latestVersion != null &&
            installedVersion.substringAfterLast('-') == latestVersion.substringAfterLast('-')
}

internal fun runtimeUpdateNeeded(
    installedVersion: String?,
    latestVersion: String?,
    deployedVersion: String? = installedVersion,
): Boolean {
    if (latestVersion == null || latestVersion == installedVersion || latestVersion == deployedVersion) return false
    if (installedVersion != null && ROOTFS_VERSION.matches(installedVersion) &&
        ROOTFS_VERSION.matches(latestVersion)
    ) {
        return installedVersion.substringBefore('-') != latestVersion.substringBefore('-')
    }
    return true
}

internal fun runtimeVersionWithSource(
    deployedVersion: String?,
    manifestVersion: String?,
    sourceCommit: String?,
): String? {
    if (deployedVersion == null || deployedVersion != manifestVersion ||
        !ROOTFS_VERSION.matches(deployedVersion) || sourceCommit == null ||
        !SOURCE_COMMIT.matches(sourceCommit)
    ) {
        return deployedVersion
    }
    return "${sourceCommit.take(12)}-${deployedVersion.substringAfterLast('-')}"
}

private val ROOTFS_VERSION = Regex("[0-9a-f]{12}-[0-9a-f]{10}")
private val SOURCE_COMMIT = Regex("[0-9a-f]{40}")
