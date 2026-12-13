"""验证 Android 装备码后端的能力协商、故障保护及 sitecustomize 门控。

Checks Android equipment-code negotiation, failure handling, and sitecustomize gating.
"""

import importlib.util
from pathlib import Path
import re
import sys
from types import SimpleNamespace as Namespace
import unittest
from unittest.mock import Mock, patch

OVERLAYS = Path(__file__).resolve().parents[2] / 'runtime/overlays'
SPEC = importlib.util.spec_from_file_location('android_equipment', OVERLAYS / 'android_equipment.py')
adapter = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(adapter)
CODE = 'MC8wLzAvMC8wXDA='


class EquipmentAdapterTest(unittest.TestCase):
    def fixture(self, method='azurpilot_android', modern=False):
        class Handler:
            @staticmethod
            def _is_equipment_code(code):
                if not isinstance(code, str):
                    return False
                code = code.strip().strip('\'"')
                return len(code) >= 16 and len(code) % 4 == 0 and bool(re.fullmatch(r'[A-Za-z0-9+/]+={0,2}', code))

        names = ('equipment_code_supported', '_code_input_adb')
        if modern:
            names += ('_code_input', '_code_export', '_code_copy', '_code_wait_preview_loaded')
        else:
            names += ('set_fastinput_ime', '_code_input_uiautomator2', '_clipboard_get')
        originals = {name: Mock(return_value=name) for name in names}
        for name, original in originals.items():
            setattr(Handler, name, original)
        module = Namespace(
            EquipmentCodeHandler=Handler,
            logger=Mock(),
            EQUIPMENT_CODE_TEXTBOX=object(),
            Timer=Mock(return_value=Namespace(reached_and_reset=lambda: True)),
            EmulatorNotRunningError=type('EmulatorNotRunningError', (Exception,), {}),
            RequestHumanTakeover=type('RequestHumanTakeover', (Exception,), {}),
        )
        adapter.patch_ap_module(module)
        handler = Handler()
        handler.config = Namespace(Emulator_ControlMethod=method)
        handler.device = Mock()
        return module, handler, originals

    def test_android_requires_explicit_host_capability(self):
        for response, expected in (
            ({'capabilities': {'equipmentCode': True}}, True),
            ({'capabilities': ['equipmentCode']}, True),
            ({'capabilityFlags': {'equipmentCode': True}}, True),
            ({'displayId': 4}, False),
            ({'capabilities': {'equipmentCode': False}}, False),
            ({'capabilities': ['inputText']}, False),
        ):
            with self.subTest(response=response):
                _, handler, originals = self.fixture()
                handler.device._azurpilot_android_call_ok.return_value = response
                self.assertEqual(handler.equipment_code_supported(), expected)
                handler.device._azurpilot_android_call_ok.assert_called_once_with({'method': 'ping'})
                originals['equipment_code_supported'].assert_not_called()

    def test_base64_special_characters_are_sent_unchanged(self):
        _, handler, originals = self.fixture()
        code = 'AbCdEf012345+/=='
        self.assertTrue(handler._code_input_adb(' "' + code + '" '))
        handler.device._azurpilot_android_call_ok.assert_called_once_with(
            {'method': 'equipment_code_input', 'code': code, 'enter': True}
        )
        originals['_code_input_adb'].assert_not_called()

    def test_input_with_preview_waits_for_focus_sends_enter_and_waits_preview(self):
        module, handler, originals = self.fixture(modern=True)
        handler.loop = Mock(return_value=range(2))
        handler._code_wait_preview_loaded = Mock(return_value=True)
        with patch.object(adapter.time, 'sleep') as sleep:
            self.assertTrue(handler._code_input(CODE))
        handler.device.click.assert_called_once_with(module.EQUIPMENT_CODE_TEXTBOX)
        sleep.assert_called_once_with(0.35)
        handler.device._azurpilot_android_call_ok.assert_called_once_with(
            {'method': 'equipment_code_input', 'code': CODE, 'enter': True}
        )
        handler._code_wait_preview_loaded.assert_called_once_with()
        originals['_code_input'].assert_not_called()

    def test_invalid_code_never_reaches_input_bridge(self):
        _, handler, _ = self.fixture()
        for code in ('', None, CODE + ';reboot', CODE + '\nreboot', 'not base64'):
            self.assertFalse(handler._code_input_adb(code))
        handler.device._azurpilot_android_call_ok.assert_not_called()

    def test_export_accepts_only_valid_code(self):
        _, handler, originals = self.fixture()
        for code, expected in ((CODE, CODE), (None, None), ('unrelated text', None)):
            handler.device._azurpilot_android_call_ok.return_value = {'code': code}
            self.assertEqual(handler._clipboard_get(), expected)
        originals['_clipboard_get'].assert_not_called()

    def test_sitecustomize_gates_all_overlays_to_android_runtime(self):
        site = OVERLAYS / 'sitecustomize.py'
        names = (
            'android_equipment',
            'android_process_compat',
            'android_device',
            'android_app_launch',
            'android_touch',
            'android_capture',
            'android_ntp',
            'android_config_compat',
        )
        mocks = {name: Mock() for name in names}
        with patch.dict(sys.modules, mocks):
            for enabled in ('0', '1'):
                with patch.dict('os.environ', {'AZURPILOT_ANDROID': enabled}):
                    exec(compile(site.read_text(encoding='utf-8'), str(site), 'exec'), {})
                for mod in mocks.values():
                    self.assertEqual(mod.install.call_count, int(enabled))


if __name__ == '__main__':
    unittest.main()
