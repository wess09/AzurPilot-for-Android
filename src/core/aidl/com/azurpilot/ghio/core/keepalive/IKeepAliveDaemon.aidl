package com.azurpilot.ghio.core.keepalive;

/**
 * 主进程与 `:daemon` 进程双向互拉绑定探针。
 *
 * Minimal liveness Binder between the main process and `:daemon` watchdog process.
 */
interface IKeepAliveDaemon {
    void ping();
}
