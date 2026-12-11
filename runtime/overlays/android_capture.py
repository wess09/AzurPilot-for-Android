"""通过只读共享内存读取 Android 虚拟屏，控制消息与像素分开传输；不可用时回退 TCP。

Reads Android virtual displays over read-only shared memory (`SCM_RIGHTS` mmap), falling back to
TCP when unavailable or non-local, and chains into primary-display routing when enabled.
"""

import array
import importlib.abc
import json
import mmap
import os
import socket
import sys
import threading
import time

TARGET_MODULE = 'module.device.method.azurpilot_android'
SOCKET_NAME = 'com.azurpilot.ghio.frames.v1'
MAX_BYTES = 32 * 1024 * 1024
MAX_LINE = 4096
RETRY_SECONDS = 30


class SharedFrameError(Exception):
    """表示共享内存截图通道失败，允许回退 TCP。 / Shared-memory capture failure permitting TCP fallback."""


class SharedFrameNotReady(SharedFrameError):
    """通道可用但虚拟屏尚无帧。 / Healthy channel with no rendered frame yet."""


class SharedFrameClient:
    """串行读取独占映射，返回与连接和映射生命周期无关的 RGB ndarray。

    Reads a connection-owned mmap serially, returning an owned RGB array independent of connection state.
    """

    def __init__(self, name=SOCKET_NAME, timeout=5):
        self.name = name
        self.timeout = timeout
        self.sock = None
        self.mapping = None
        self.capacity = 0
        self.pid = os.getpid()
        self.lock = threading.RLock()
        self.last_metadata = None

    def close(self):
        """关闭套接字与内存映射。 / Idempotently closes the socket and mmap."""
        if self.sock is not None:
            self.sock.close()
            self.sock = None
        if self.mapping is not None:
            self.mapping.close()
            self.mapping = None
        self.capacity = 0

    def _response(self, receive_fd=False):
        header = bytearray()
        fds = []
        try:
            while b'\n' not in header:
                if receive_fd:
                    data, ancillary, flags, _ = self.sock.recvmsg(
                        MAX_LINE, socket.CMSG_SPACE(8 * array.array('i').itemsize)
                    )
                    for level, kind, payload in ancillary:
                        if level == socket.SOL_SOCKET and kind == socket.SCM_RIGHTS:
                            received = array.array('i')
                            received.frombytes(payload[: len(payload) - len(payload) % received.itemsize])
                            fds.extend(received)
                    if flags & socket.MSG_CTRUNC:
                        raise SharedFrameError('truncated descriptors')
                else:
                    data = self.sock.recv(MAX_LINE)
                if not data:
                    raise SharedFrameError('capture channel closed')
                header.extend(data)
                if len(header) > MAX_LINE:
                    raise SharedFrameError('response line too long')
            line, extra = bytes(header).split(b'\n', 1)
            if extra:
                raise SharedFrameError('unexpected response bytes')
            response = json.loads(line)
            if not isinstance(response, dict):
                raise SharedFrameError('invalid response')
            if not response.get('ok'):
                if response.get('error') == 'no frame available':
                    raise SharedFrameNotReady('no frame available')
                raise SharedFrameError(response.get('error', 'capture failed'))
            if receive_fd:
                if len(fds) != 1 or response.get('version') != 1:
                    raise SharedFrameError('invalid shared-memory handshake')
                capacity = response.get('capacity')
                if type(capacity) is not int or not 0 < capacity <= MAX_BYTES:
                    raise SharedFrameError('invalid shared-memory capacity')
                self.mapping = mmap.mmap(fds[0], capacity, flags=mmap.MAP_SHARED, prot=mmap.PROT_READ)
                self.capacity = capacity
            return response
        finally:
            for fd in fds:
                os.close(fd)

    def _connect(self):
        self.close()
        try:
            self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            self.sock.settimeout(self.timeout)
            self.sock.connect('\0' + self.name)
            self.sock.sendall(b'{"method":"open","version":1}\n')
            self._response(receive_fd=True)
        except Exception:
            self.close()
            raise

    def capture(self):
        """读取最新帧并返回连续 RGB ndarray。 / Captures the latest BGR frame as contiguous RGB."""
        import numpy as np

        if self.pid != os.getpid():
            self.close()
            self.pid = os.getpid()
            self.lock = threading.RLock()
        with self.lock:
            for attempt in range(2):
                try:
                    if self.sock is None:
                        self._connect()
                    self.sock.sendall(b'{"method":"screencap"}\n')
                    response = self._response()
                    width, height = response.get('width'), response.get('height')
                    length = response.get('length')
                    if (
                        type(width) is not int
                        or type(height) is not int
                        or width <= 0
                        or height <= 0
                        or response.get('channels') != 3
                        or type(length) is not int
                        or length != width * height * 3
                        or length > self.capacity
                    ):
                        raise SharedFrameError('invalid frame geometry')
                    self.last_metadata = response
                    return np.ndarray((height, width, 3), dtype=np.uint8, buffer=self.mapping)[..., ::-1].copy()
                except SharedFrameNotReady:
                    # Server retained the mapping; the next capture may use this connection.
                    raise
                except (OSError, ValueError, SharedFrameError):
                    self.close()
                    if attempt:
                        raise


def patch_ap_module(module):
    """幂等接入本机共享内存截图。 / Idempotently installs local shared-memory capture."""
    backend = module.AzurPilotAndroid
    if getattr(backend, '_android_capture_adapter', False):
        return
    original = backend.screenshot_azurpilot_android

    def screenshot(self):
        if (
            getattr(self, 'azurpilot_android_addr', '') == '127.0.0.1:22301'
            and hasattr(socket, 'SCM_RIGHTS')
            and os.environ.get('AZURPILOT_ANDROID_CAPTURE', 'auto') != 'tcp'
        ):
            retry_at = getattr(self, '_android_capture_retry_at', 0)
            if time.monotonic() >= retry_at:
                try:
                    client = getattr(self, '_android_frame_client', None)
                    if client is None:
                        client = self._android_frame_client = SharedFrameClient()
                    image = client.capture()
                    self.android_capture_transport = 'shared_memory'
                    return image
                except SharedFrameNotReady as error:
                    from module.exception import GameNotRunningError, ScriptError

                    if self.app_current_azurpilot_android() != self.package:
                        raise GameNotRunningError(
                            f'Android virtual display has no game frame: {self.package}'
                        ) from error
                    raise ScriptError('Android virtual display has no frame available') from error
                except (OSError, ValueError, SharedFrameError) as error:
                    self._android_capture_retry_at = time.monotonic() + RETRY_SECONDS
                    module.logger.warning(f'Android 共享内存截图暂不可用，回退 TCP: {error}')
        self.android_capture_transport = 'tcp'
        try:
            return original(self)
        except Exception as error:
            from module.exception import GameNotRunningError, ScriptError

            # 空虚拟屏尚未产生首帧：游戏未运行应进入正常启动恢复，不消耗脚本错误重试。
            if isinstance(error, ScriptError) and str(error).startswith(
                'AzurPilotAndroid proxy error: no frame available'
            ):
                current = self.app_current_azurpilot_android()
                if current != self.package:
                    raise GameNotRunningError(
                        f'Android virtual display has no game frame: {self.package}'
                    ) from error
            raise

    backend.screenshot_azurpilot_android = screenshot
    backend._android_capture_adapter = True


class _Loader(importlib.abc.Loader):
    def __init__(self, original):
        self.original = original

    def create_module(self, spec):
        return self.original.create_module(spec)

    def exec_module(self, module):
        self.original.exec_module(module)
        patch_ap_module(module)
        _patch_primary_display(module)


class _Finder(importlib.abc.MetaPathFinder):
    _android_capture_adapter = True

    def find_spec(self, fullname, path, target=None):
        if fullname != TARGET_MODULE:
            return None
        remaining = sys.meta_path[sys.meta_path.index(self) + 1 :]
        for finder in remaining:
            spec = finder.find_spec(fullname, path, target)
            if spec is not None:
                if spec.loader:
                    spec.loader = _Loader(spec.loader)
                return spec
        return None


def _patch_primary_display(module):
    if os.environ.get('AZURPILOT_PRIMARY_SOCKET'):
        from android_primary_display import patch_ap_module as patch_primary

        patch_primary(module)


def install():
    """延迟安装截图适配器及主屏路由。 / Installs capture adapter and chains primary-display routing."""
    module = sys.modules.get(TARGET_MODULE)
    if module is not None:
        patch_ap_module(module)
        _patch_primary_display(module)
    if not any(getattr(finder, '_android_capture_adapter', False) for finder in sys.meta_path):
        sys.meta_path.insert(0, _Finder())
