"""验证虚拟屏前台检测的 ROM 格式兼容、屏幕隔离和延迟安装。

Verifies ROM header parsing, virtual display scoping, and lazy adapter installation.
"""

import importlib.util
from pathlib import Path
import sys
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch

OVERLAYS = Path(__file__).resolve().parents[2] / 'runtime/overlays'
spec = importlib.util.spec_from_file_location('android_device', OVERLAYS / 'android_device.py')
adapter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(adapter)

WINDOWS = '''
  Display: mDisplayId=0 stacks=7
    mCurrentFocus=Window{host u0 com.azurpilot.ghio/.MainActivity}
    displayId=0
  Display: mDisplayId=7 stacks=1
    mCurrentFocus=Window{game u0 com.bilibili.azurlane/com.manjuu.azurlane.MainActivity}
    displayId=7
'''
ACTIVITIES = '''
Display #0 (activities from top to bottom):
  mResumedActivity: ActivityRecord{host u0 com.azurpilot.ghio/.MainActivity t10}
Display #7 (activities from top to bottom):
  mResumedActivity: ActivityRecord{game u0 com.bilibili.azurlane/com.manjuu.azurlane.MainActivity t11}
'''
GAME = 'com.bilibili.azurlane'


class DisplayParserTest(unittest.TestCase):
    def test_miui_colon_headers_do_not_return_primary_app(self):
        self.assertEqual(adapter.focused_package(WINDOWS, 7), GAME)

    def test_supported_header_formats(self):
        for title in ('Display: mDisplayId=7', 'Display #7:', 'Display 7:', 'Display id=unused displayId=7'):
            with self.subTest(title=title):
                output = WINDOWS.replace('Display: mDisplayId=7 stacks=1', title)
                self.assertEqual(adapter.focused_package(output, 7), GAME)

    def test_display_id_is_exact_and_not_a_substring(self):
        output = WINDOWS.replace('mDisplayId=7', 'mDisplayId=70')
        self.assertEqual(adapter.focused_package(output, 7), '')
        self.assertEqual(adapter.focused_package(output, 70), GAME)

    def test_missing_display_never_falls_back_to_primary_focus(self):
        self.assertEqual(adapter.focused_package(WINDOWS, 8), '')

    def test_resumed_activity_is_scoped_to_target_display(self):
        self.assertEqual(adapter.focused_package(ACTIVITIES, 7, activity=True), GAME)
        self.assertEqual(adapter.focused_package(ACTIVITIES, 8, activity=True), '')


class DeviceAdapterTest(unittest.TestCase):
    def fixture(self, output=WINDOWS):
        class Backend:
            app_current_azurpilot_android = Mock()
            app_start_azurpilot_android = Mock()
            screenshot_azurpilot_android = Mock()

        module = SimpleNamespace(AzurPilotAndroid=Backend, logger=Mock())
        adapter.patch_ap_module(module)
        device = Backend()
        device.azurpilot_android_display_id = 7
        device.azurpilot_android_shell_output = Mock(return_value=output)
        return module, device

    def test_patched_backend_reads_virtual_display(self):
        module, device = self.fixture()
        self.assertEqual(device.app_current_azurpilot_android(), GAME)
        self.assertEqual(device.azurpilot_android_shell_output.call_count, 1)
        module.logger.attr.assert_called_once_with('App current (azurpilot_android)', GAME)

    def test_no_window_focus_uses_target_resumed_activity(self):
        _, device = self.fixture()
        device.azurpilot_android_shell_output.side_effect = ['', ACTIVITIES]
        self.assertEqual(device.app_current_azurpilot_android(), GAME)
        self.assertEqual(
            [call.args[0] for call in device.azurpilot_android_shell_output.call_args_list],
            ['dumpsys window displays', 'dumpsys activity activities'],
        )

    def test_install_is_idempotent(self):
        module, device = self.fixture()
        current = type(device).app_current_azurpilot_android
        with patch.dict(sys.modules, {adapter.TARGET_MODULE: module}), patch.object(
            sys, 'meta_path', list(sys.meta_path)
        ):
            adapter.install()
            adapter.install()
            self.assertIs(type(device).app_current_azurpilot_android, current)
            self.assertEqual(
                sum(getattr(finder, '_android_display_adapter', False) for finder in sys.meta_path),
                1,
            )


if __name__ == '__main__':
    unittest.main()
