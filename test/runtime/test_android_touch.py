"""Touch v1 transport and dorm decisions with a deterministic bridge."""

import importlib.util
import json
from pathlib import Path
import threading
from types import SimpleNamespace
import unittest
from unittest.mock import Mock

spec = importlib.util.spec_from_file_location(
    'android_touch', Path(__file__).resolve().parents[2] / 'runtime/overlays/android_touch.py'
)
touch = importlib.util.module_from_spec(spec)
spec.loader.exec_module(touch)


class Socket:
    def __init__(self, capabilities):
        self.capabilities = capabilities
        self.calls = []
        self.reply = bytearray()
        self.closed = False
        self.drop = None

    def sendall(self, line):
        assert not self.closed and not self.reply
        request = json.loads(line)
        self.calls.append(request)
        response = dict(id=request['id'], ok=True)
        action = request.get('action')
        if action:
            if self.drop == action:
                return
            response['state'] = 'pressed' if action in ('down', 'move') else 'idle'
        elif request['method'] == 'ping' and self.capabilities is not None:
            response['capabilities'] = self.capabilities
        self.reply.extend(json.dumps(response).encode() + b'\n')

    def recv(self, n):
        chunk = self.reply[:n]
        del self.reply[:n]
        return bytes(chunk)

    def close(self):
        self.closed = True


class TouchTest(unittest.TestCase):
    def setUp(self):
        self.sock = Socket(['touch_v1', 'equipmentCode'])
        self.next_socket = self.sock

        class Device:
            _azurpilot_android_sock = None
            _azurpilot_android_lock = threading.RLock()
            _azurpilot_android_req_id = 0

            def _azurpilot_android_connect(device):
                return self.next_socket

            def _azurpilot_android_call_locked(device, payload, frame):
                if Device._azurpilot_android_sock is None:
                    Device._azurpilot_android_sock = device._azurpilot_android_connect()
                return touch._once(Device, Device._azurpilot_android_sock, payload)

            def _azurpilot_android_call(device, payload):
                return device._azurpilot_android_call_locked(payload, None)

            def screenshot(device):
                device._azurpilot_android_call({'method': 'screencap'})
                device.image = device.fill

        touch.patch_device(SimpleNamespace(AzurPilotAndroid=Device, logger=Mock(),
                                           AzurPilotAndroidBridgeError=EOFError, ScriptError=RuntimeError))
        self.device = Device()
        self.device.sleep = Mock()
        self.device.fill = self.device.image = 21952

        class Dorm:
            _dorm_feed_long_tap = Mock()
            _popup_offset = (1, 1)

        self.point = Mock(return_value=(500, 400))
        touch.patch_dorm(SimpleNamespace(RewardDorm=Dorm, random_rectangle_point=self.point, POPUP_CONFIRM=1))
        self.dorm = Dorm()
        self.dorm.config = SimpleNamespace(Emulator_ControlMethod='azurpilot_android')
        self.dorm.device = self.device
        self.dorm._dorm_has_food = Mock(return_value=True)
        self.dorm.info_bar_count = Mock(return_value=0)
        self.dorm.appear = Mock(side_effect=[False, True])
        self.button = SimpleNamespace(button=(490, 390, 510, 410))

    def test_hold_has_one_point_fresh_frames_and_release(self):
        self.dorm._dorm_feed_long_tap(self.button, 4)
        self.point.assert_called_once_with(self.button.button)
        calls = self.sock.calls
        self.assertEqual([c.get('action', c['method']) for c in calls if c['method'] != 'ping'],
                         ['down', 'move', 'screencap', 'move', 'screencap', 'up', 'screencap'])
        self.assertEqual(len({c['gesture_id'] for c in calls if 'action' in c}), 1)
        self.assertEqual(len({c['id'] for c in calls}), len(calls))
        self.assertEqual([(c['x'], c['y']) for c in calls if 'x' in c], [(500, 400)] * 3)
        self.assertTrue(self.device._azurpilot_android_call({'method': 'ping'})['capabilities']['equipmentCode'])

    def test_old_bridge_refreshes_after_four_clicks(self):
        def click(button, count):
            self.device.fill += count * 5000
        self.device.multi_click = Mock(side_effect=click)
        for caps in (None, {'equipmentCode': True}, ['appFocus']):
            self.sock.capabilities = caps
            self.device.fill = self.device.image = 21952
            self.dorm._dorm_feed_long_tap(self.button, (42000 - self.device.image) // 5000)
            self.assertEqual(self.device.image, 41952)
            self.assertEqual((42000 - self.device.image) // 5000, 0)
        self.assertFalse(any('action' in c for c in self.sock.calls))

    def test_lost_reply_disconnects_without_replay_and_reprobes(self):
        self.device._azurpilot_android_call({'method': 'ping'})
        self.sock.drop = 'down'
        self.next_socket = Socket([])
        self.dorm._dorm_feed_long_tap(self.button, 4)
        self.assertTrue(self.sock.closed)
        self.assertEqual([c['action'] for c in self.sock.calls if 'action' in c], ['down'])
        self.assertEqual([c['method'] for c in self.next_socket.calls], ['ping', 'screencap'])
        self.assertFalse(self.device.android_dorm_hold((500, 400), lambda: True, 5))

    def test_recognition_exception_cancels_before_propagating(self):
        self.dorm.appear.side_effect = ValueError('recognition')
        with self.assertRaises(ValueError):
            self.dorm._dorm_feed_long_tap(self.button, 4)
        self.assertEqual(self.sock.calls[-1]['action'], 'cancel')
        self.assertIsNone(self.device._touch_socket)
