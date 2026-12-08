"""让 Android 时间读取使用后台 NTP，避免 DNS 和 UDP 查询阻塞截图及调度。

Uses background NTP in Android so DNS and UDP queries cannot block screenshots or scheduling.
"""

import importlib.abc
import os
import sys
import threading
import time as time_
from typing import Any, Dict

TARGET_MODULE = 'module.config.time_source'


def initialize(source):
    """保留已有缓存，为异步刷新增加进程内状态。 / Initializes per-process async state."""
    source._refreshing = False
    source._refresh_thread = None
    source._ntp_pid = os.getpid()


class BackgroundTime:
    """异步刷新网络校时，查询失败或未完成时立即返回设备/缓存时间。

    Asynchronous NTP wrapper returning cached or local device time immediately without blocking.
    """

    def _ensure_process(self):
        if self._ntp_pid != os.getpid():
            self._lock = threading.RLock()
            initialize(self)

    def refresh(self, force: bool = False) -> bool:
        """请求后台校时并立即返回当前校准缓存标记。 / Triggers async refresh and returns status."""
        self._ensure_process()
        if not self.enabled:
            return False
        with self._lock:
            current = time_.monotonic()
            if self._refreshing:
                return self.synced
            if not force and self.synced and current - self.last_sync_monotonic < self.refresh_interval:
                return True
            if not force and current < self.retry_after_monotonic:
                return self.synced
            self._refreshing = True
            worker = threading.Thread(
                target=self._refresh_in_background,
                name='AzurPilot-NTP',
                daemon=True,
            )
            self._refresh_thread = worker
            try:
                worker.start()
            except Exception:
                self._refreshing = False
                raise
            return self.synced

    def _refresh_in_background(self) -> None:
        try:
            errors = []
            for server in self.servers:
                try:
                    offset = self._query_server(server)
                except Exception as e:
                    errors.append(f'{server}: {e}')
                    continue

                with self._lock:
                    self.offset = offset
                    self.base_timestamp = time_.time() + offset
                    self.base_monotonic = time_.monotonic()
                    self.server = server
                    self.synced = True
                    self.last_sync_monotonic = self.base_monotonic
                    self.retry_after_monotonic = 0.0
                    self._warned = False
                self._log_info(f'网络时间已校准: {server}, offset={offset:.3f}s')
                return

            with self._lock:
                self.retry_after_monotonic = time_.monotonic() + self.retry_interval
                warn = not self._warned
                self._warned = True
                fallback = '上次校准结果' if self.synced else '本机时间'
            if warn:
                detail = '; '.join(errors) if errors else '没有可用服务器'
                self._log_warning(f'NTP 校时失败，继续使用{fallback}（未阻塞调度）: {detail}')
        finally:
            with self._lock:
                self._refreshing = False

    def timestamp(self) -> float:
        """立即读取时间快照。 / Returns current timestamp snapshot without blocking."""
        self.refresh()
        with self._lock:
            if self.synced:
                return self.base_timestamp + (time_.monotonic() - self.base_monotonic)
            return time_.time() + self.offset

    def status(self) -> Dict[str, Any]:
        """获取当前网络校时状态。 / Returns current NTP synchronization status."""
        self.refresh()
        with self._lock:
            return {
                'enabled': self.enabled,
                'synced': self.synced,
                'server': self.server or '-',
                'offset': self.offset,
                'refresh_interval': self.refresh_interval,
                'last_sync_elapsed': (
                    time_.monotonic() - self.last_sync_monotonic if self.synced else None
                ),
            }


def patch_module(module):
    """为 NetworkTimeSource 及单例接线，若上游已是后台模式则保持不变。

    Patches NetworkTimeSource when upstream refresh is still synchronous.
    """
    cls = module.NetworkTimeSource
    if getattr(cls, '_android_ntp_adapter', False):
        module._android_ntp_adapter = True
        return
    if hasattr(cls, '_refresh_in_background'):
        module._android_ntp_adapter = True
        return
    original_init = cls.__init__

    def init(self):
        original_init(self)
        initialize(self)

    cls.__init__ = init
    for name in ('_ensure_process', 'refresh', '_refresh_in_background', 'timestamp', 'status'):
        setattr(cls, name, getattr(BackgroundTime, name))
    initialize(module.network_time)
    cls._android_ntp_adapter = True
    module._android_ntp_adapter = True


class _Loader(importlib.abc.Loader):
    def __init__(self, original):
        self.original = original

    def create_module(self, spec):
        return self.original.create_module(spec)

    def exec_module(self, module):
        self.original.exec_module(module)
        patch_module(module)


class _Finder(importlib.abc.MetaPathFinder):
    _android_ntp_adapter = True

    def find_spec(self, fullname, path, target=None):
        if fullname != TARGET_MODULE:
            return None
        for finder in sys.meta_path[sys.meta_path.index(self) + 1 :]:
            spec = finder.find_spec(fullname, path, target)
            if spec is not None:
                if spec.loader:
                    spec.loader = _Loader(spec.loader)
                return spec
        return None


def install():
    """安装后台 NTP 导入钩子。 / Installs background NTP import hook idempotently."""
    if TARGET_MODULE in sys.modules:
        patch_module(sys.modules[TARGET_MODULE])
    if not any(getattr(finder, '_android_ntp_adapter', False) for finder in sys.meta_path):
        sys.meta_path.insert(0, _Finder())
