"""游戏未启动造成的空帧应进入启动恢复，真实截图错误仍然上报。"""
import importlib.util
from pathlib import Path
from types import SimpleNamespace
import sys
import unittest
from unittest.mock import Mock, patch

spec = importlib.util.spec_from_file_location('capture', Path(__file__).resolve().parents[2] / 'runtime/overlays/android_capture.py')
capture = importlib.util.module_from_spec(spec)
spec.loader.exec_module(capture)

class ScriptError(Exception): pass
class GameNotRunningError(Exception): pass

class CaptureRecoveryTest(unittest.TestCase):
    def check_error(self, current, message, expected):
        class Backend:
            azurpilot_android_addr = 'remote:22301'
            package = 'game.package'
            app_current_azurpilot_android = Mock(return_value=current)
            screenshot_azurpilot_android = Mock(side_effect=ScriptError(message))
        capture.patch_ap_module(SimpleNamespace(AzurPilotAndroid=Backend))
        with patch.dict(sys.modules, {'module.exception': SimpleNamespace(
            ScriptError=ScriptError, GameNotRunningError=GameNotRunningError
        )}):
            with self.assertRaises(expected):
                Backend().screenshot_azurpilot_android()

    def test_empty_display_without_game_recovers(self):
        self.check_error('', 'AzurPilotAndroid proxy error: no frame available: display=18', GameNotRunningError)

    def test_running_game_capture_failure_is_not_hidden(self):
        self.check_error('game.package', 'AzurPilotAndroid proxy error: no frame available: display=18', ScriptError)

    def test_other_errors_are_not_hidden(self):
        self.check_error('', 'AzurPilotAndroid proxy error: invalid request', ScriptError)

if __name__ == '__main__': unittest.main()
