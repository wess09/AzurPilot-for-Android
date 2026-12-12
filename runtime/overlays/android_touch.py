"""Interruptible single-finger dorm feeding on the virtual display only."""

import importlib.abc
import json
import sys
import time
import uuid

DEVICE = 'module.device.method.azurpilot_android'
DORM = 'module.dorm.dorm'


class TouchError(Exception):
    pass


def _once(backend, sock, payload):
    """One exchange, leaving any following screencap bytes for the normal frame reader."""
    backend._azurpilot_android_req_id += 1
    seq = backend._azurpilot_android_req_id
    sock.sendall(json.dumps(dict(payload, id=seq)).encode() + b'\n')
    line = bytearray()
    while len(line) < 256 * 1024:
        byte = sock.recv(1)
        if not byte:
            raise OSError('Android bridge closed during touch')
        if byte == b'\n':
            break
        line.extend(byte)
    else:
        raise OSError('Android bridge response too long')
    try:
        result = json.loads(line)
    except ValueError as exc:
        raise OSError('Invalid Android bridge response') from exc
    if not isinstance(result, dict) or result.get('id') != seq:
        raise OSError('Unexpected Android bridge request ID')
    return result


def patch_device(module):
    backend = module.AzurPilotAndroid
    if getattr(backend, '_android_touch_adapter', False):
        return
    connect = backend._azurpilot_android_connect
    call = backend._azurpilot_android_call_locked
    backend._touch_socket = None

    def open_socket(self):
        sock = connect(self)
        try:
            if not _once(backend, sock, {'method': 'ping'}).get('ok'):
                raise OSError('Android bridge ping failed')
            return sock
        except BaseException:
            sock.close()
            raise

    def disconnect(sock):
        if backend._azurpilot_android_sock is sock:
            backend._azurpilot_android_sock = None
        sock.close()

    def locked(self, payload, frame=None):
        # Keep frames and all touch actions pinned to the probed TCP connection.
        sock = backend._touch_socket
        method = payload.get('method')
        if sock is not None or method == 'touch':
            if sock is None or backend._azurpilot_android_sock is not sock:
                raise TouchError('Touch connection lost')
            if method not in ('touch', 'ping', 'screencap') or frame is not None:
                raise TouchError('Device operation during touch')
            try:
                return _once(backend, sock, payload)
            except BaseException:
                disconnect(sock)
                raise
        result = call(self, payload, frame)
        # Older launch and equipment adapters read boolean flags.
        if method == 'ping':
            capabilities = result.get('capabilities')
            if isinstance(capabilities, list):
                result['capabilities'] = {name: True for name in capabilities if isinstance(name, str)}
            elif not isinstance(capabilities, dict):
                result['capabilities'] = {}
        return result

    def hold(self, point, stop, seconds):
        with self._azurpilot_android_lock:
            ping = self._azurpilot_android_call({'method': 'ping'})
            if not ping.get('ok') or ping['capabilities'].get('touch_v1') is not True:
                return False
            sock = backend._azurpilot_android_sock
            gesture = str(uuid.uuid4())

            def send(action):
                data = dict(method='touch', action=action, gesture_id=gesture)
                if action in ('down', 'move'):
                    data.update(x=int(point[0]), y=int(point[1]))
                result = self._azurpilot_android_call(data)
                expected = 'pressed' if action in ('down', 'move') else 'idle'
                if not result.get('ok') or result.get('state') != expected:
                    raise TouchError(result.get('error', 'Unexpected touch state'))

            backend._touch_socket = sock
            released = False
            try:
                deadline = time.monotonic() + min(seconds, 28)
                send('down')
                while time.monotonic() < deadline:
                    send('move')
                    self.screenshot()
                    if stop():
                        break
                send('up')
                released = True
            except (TouchError, OSError, module.AzurPilotAndroidBridgeError, module.ScriptError) as exc:
                module.logger.warning(f'Android 长按中断，重新识别喂食状态: {exc}')
            finally:
                try:
                    if not released and backend._azurpilot_android_sock is sock:
                        try:
                            send('cancel')
                        except (TouchError, OSError):
                            disconnect(sock)
                finally:
                    backend._touch_socket = None
            # Even a lost down acknowledgement may have consumed food. Never replay the batch.
            return True

    backend._azurpilot_android_connect = open_socket
    backend._azurpilot_android_call_locked = locked
    backend.android_dorm_hold = hold
    backend._android_touch_adapter = True


def patch_dorm(module):
    dorm = module.RewardDorm
    if getattr(dorm, '_android_touch_adapter', False):
        return
    original = dorm._dorm_feed_long_tap

    def feed(self, button, count):
        if self.config.Emulator_ControlMethod != 'azurpilot_android' or count <= 3:
            return original(self, button, count)
        device = self.device

        def stop():
            return (not self._dorm_has_food(button) or self.info_bar_count()
                    or self.appear(module.POPUP_CONFIRM, offset=self._popup_offset))

        if getattr(device, '_android_primary_display', False) or not device.android_dorm_hold(
            module.random_rectangle_point(button.button), stop, count // 5 + 5
        ):
            device.multi_click(button, count)
        # The pinned upstream loop reuses this frame for popups and the next inventory/fill OCR.
        device.sleep(0.2)
        device.screenshot()

    dorm._dorm_feed_long_tap = feed
    dorm._android_touch_adapter = True


class _Finder(importlib.abc.MetaPathFinder):
    def find_spec(self, fullname, path, target=None):
        if fullname not in (DEVICE, DORM):
            return None
        for finder in sys.meta_path[sys.meta_path.index(self) + 1:]:
            spec = finder.find_spec(fullname, path, target)
            if spec is not None:
                if spec.loader:
                    spec.loader = _Loader(spec.loader)
                return spec
        return None


class _Loader(importlib.abc.Loader):
    def __init__(self, original):
        self.original = original

    def create_module(self, spec):
        return self.original.create_module(spec)

    def exec_module(self, module):
        self.original.exec_module(module)
        (patch_device if module.__name__ == DEVICE else patch_dorm)(module)


def install():
    for name, patch in ((DEVICE, patch_device), (DORM, patch_dorm)):
        if name in sys.modules:
            patch(sys.modules[name])
    if not any(isinstance(finder, _Finder) for finder in sys.meta_path):
        sys.meta_path.insert(0, _Finder())
