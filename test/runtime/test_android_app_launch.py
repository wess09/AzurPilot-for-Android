"""验证原生分辨率准备、特权桥应用启动通知、启动聚焦、能力协商及导入钩子组合。

Verifies native-resolution preparation, bridge `app_start`, launch focus, capability
negotiation, failure handling, and import-hook composition.
"""

import importlib.util
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

OVERLAYS = Path(__file__).resolve().parents[2] / 'runtime/overlays'
spec = importlib.util.spec_from_file_location('android_app_launch', OVERLAYS / 'android_app_launch.py')
adapter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(adapter)
GAME = 'com.bilibili.azurlane'


class LaunchAdapterTest(unittest.TestCase):
    """钉住聚焦与准备契约，并覆盖 app_start 能力分支。"""

    def fixture(self):
        calls = Mock()

        class Backend:
            app_start_azurpilot_android = calls.launch

        module = SimpleNamespace(AzurPilotAndroid=Backend, logger=Mock())
        adapter.patch_ap_module(module)
        device = Backend()
        device.package = GAME
        device._azurpilot_android_call = calls.bridge
        calls.launch.return_value = 'upstream result'
        ping = {
            'ok': True,
            'displayId': 7,
            'capabilities': {'appFocus': True, 'nativeGameResolution': True},
        }
        calls.bridge.side_effect = [ping, {'ok': True}, ping, {'ok': True}]
        return module, device, calls

    def test_explicit_launch_arguments_and_order_are_preserved(self):
        _, device, calls = self.fixture()
        self.assertEqual(
            device.app_start_azurpilot_android('com.other', '.Main', False),
            'upstream result',
        )
        self.assertEqual(
            [call[0] for call in calls.mock_calls],
            ['bridge', 'bridge', 'launch', 'bridge', 'bridge'],
        )
        self.assertEqual(
            calls.bridge.call_args_list[1].args[0],
            {'method': 'app_prepare', 'package': 'com.other', 'displayId': 7},
        )
        calls.launch.assert_called_once_with(device, package='com.other', activity='.Main', wait=False)
        self.assertEqual(
            calls.bridge.call_args.args[0],
            {'method': 'app_focus', 'package': 'com.other', 'displayId': 7},
        )

    def test_bridge_app_start_capability_replaces_shell_am_start(self):
        _, device, calls = self.fixture()
        ping = {
            'ok': True,
            'displayId': 7,
            'capabilities': {'appFocus': True, 'nativeGameResolution': True, 'appStart': True},
        }
        calls.bridge.side_effect = [ping, {'ok': True}, {'ok': True}, ping, {'ok': True}]
        self.assertIsNone(device.app_start_azurpilot_android('com.other', '.Main', False))
        calls.launch.assert_not_called()
        self.assertEqual(
            [call.args[0] for call in calls.bridge.call_args_list],
            [
                {'method': 'ping'},
                {'method': 'app_prepare', 'package': 'com.other', 'displayId': 7},
                {'method': 'app_start', 'package': 'com.other', 'activity': '.Main', 'displayId': 7},
                {'method': 'ping'},
                {'method': 'app_focus', 'package': 'com.other', 'displayId': 7},
            ],
        )

    def test_default_package_comes_from_configuration(self):
        _, device, calls = self.fixture()
        device.app_start_azurpilot_android()
        calls.launch.assert_called_once_with(device, package=None, activity=None, wait=True)
        self.assertEqual(calls.bridge.call_args.args[0]['package'], GAME)

    def test_existing_primary_login_waits_without_restarting_or_focusing(self):
        _, device, calls = self.fixture()
        calls.bridge.side_effect = [
            {'ok': True, 'displayId': 7, 'loginOnPrimary': True},
            {'ok': True, 'displayId': 7, 'loginOnPrimary': True},
            {'ok': True, 'displayId': 7, 'loginOnPrimary': False},
        ]
        with patch.object(adapter.time, 'sleep'):
            self.assertIsNone(device.app_start_azurpilot_android())
        calls.launch.assert_not_called()
        self.assertEqual([call.args[0]['method'] for call in calls.bridge.call_args_list], ['ping'] * 3)

    def test_login_reported_by_bridge_skips_focus_when_wait_is_disabled(self):
        _, device, calls = self.fixture()
        calls.bridge.side_effect = [
            {'ok': True, 'displayId': 7, 'capabilities': {'appStart': True}},
            {'ok': True, 'displayId': 7, 'loginOnPrimary': True},
        ]
        with patch.object(adapter.time, 'sleep') as sleep:
            self.assertIsNone(device.app_start_azurpilot_android(wait=False))
        calls.launch.assert_not_called()
        sleep.assert_not_called()
        self.assertEqual([call.args[0]['method'] for call in calls.bridge.call_args_list], ['ping', 'app_start'])

    def test_login_that_begins_during_focus_pauses_at_primary_screen(self):
        _, device, calls = self.fixture()
        ping = {'ok': True, 'displayId': 7, 'capabilities': {'appStart': True, 'appFocus': True}}
        calls.bridge.side_effect = [
            ping, {'ok': True}, ping, {'ok': True, 'loginOnPrimary': True},
            {'ok': True, 'loginOnPrimary': False},
        ]
        with patch.object(adapter.time, 'sleep'):
            self.assertIsNone(device.app_start_azurpilot_android())
        calls.launch.assert_not_called()
        self.assertEqual(
            [call.args[0]['method'] for call in calls.bridge.call_args_list],
            ['ping', 'app_start', 'ping', 'app_focus', 'ping'],
        )

    def test_original_failure_does_not_request_focus(self):
        _, device, calls = self.fixture()
        calls.launch.side_effect = RuntimeError('launch failed')
        with self.assertRaisesRegex(RuntimeError, 'launch failed'):
            device.app_start_azurpilot_android()
        self.assertEqual(
            [call.args[0]['method'] for call in calls.bridge.call_args_list],
            ['ping', 'app_prepare'],
        )

    def test_old_bridge_keeps_original_launch_without_unknown_endpoint(self):
        module, device, calls = self.fixture()
        calls.bridge.side_effect = [{'ok': True, 'displayId': 7}] * 2
        self.assertEqual(device.app_start_azurpilot_android(), 'upstream result')
        self.assertEqual(
            [call.args[0] for call in calls.bridge.call_args_list],
            [{'method': 'ping'}] * 2,
        )
        module.logger.warning.assert_called_once()

    def test_install_is_idempotent_for_loaded_modules(self):
        module, device, calls = self.fixture()
        current = type(device).app_start_azurpilot_android
        with patch.dict(sys.modules, {adapter.TARGET_MODULE: module}), patch.object(
            sys, 'meta_path', list(sys.meta_path)
        ):
            adapter.install()
            adapter.install()
            self.assertIs(type(device).app_start_azurpilot_android, current)
            self.assertEqual(
                sum(getattr(finder, '_android_launch_adapter', False) for finder in sys.meta_path),
                1,
            )
        device.app_start_azurpilot_android()
        self.assertEqual(calls.launch.call_count, 1)


if __name__ == '__main__':
    unittest.main()
