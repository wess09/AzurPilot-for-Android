"""验证配置兼容层的描述符转发、patch 参数定位与导入 sanitize 接线。

Verifies config compatibility wrapper descriptor forwarding, patch sanitization, and import gating.
"""

import importlib.util
import inspect
import json
from pathlib import Path
import re
from types import SimpleNamespace
import unittest

OVERLAYS = Path(__file__).resolve().parents[2] / 'runtime/overlays'
spec = importlib.util.spec_from_file_location('android_config_compat', OVERLAYS / 'android_config_compat.py')
compat = importlib.util.module_from_spec(spec)
spec.loader.exec_module(compat)


def change_of(change, key):
    return change[key] if isinstance(change, dict) else getattr(change, key)


class ConfigCompatTest(unittest.TestCase):
    MICROSECOND = '2026-11-08 12:00:00.123456'
    WHOLE_SECOND = '2026-11-08 12:00:00'

    def make_service(self, sync_kind):
        service = self

        class FakeConfigService:
            def validate(self, path, value):
                if isinstance(value, str) and re.fullmatch(
                    r'\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}', value
                ) is None:
                    raise ValueError(f'bad datetime: {path}')
                return path.split('.')

            if sync_kind == 'static':
                @staticmethod
                def _sync_record_time(fields, arg, now=None):
                    if arg.endswith('Enable'):
                        fields['EnableRecord'] = service.MICROSECOND
            else:
                def _sync_record_time(self, fields, arg, now=None):
                    if arg.endswith('Enable'):
                        fields['EnableRecord'] = service.MICROSECOND

            def patch(self, name, revision, changes, *, require_revision=False, dry_run=False):
                data = {}
                edited = {}
                for change in changes:
                    task, group, arg = self.validate(change_of(change, 'path'), change_of(change, 'value'))
                    data.setdefault(task, {}).setdefault(group, {})[arg] = change_of(change, 'value')
                    edited.setdefault((task, group), set()).add(arg)
                for (task, group), args in edited.items():
                    fields = data[task][group]
                    for arg in args:
                        self._sync_record_time(fields, arg, None)
                return {'instance': name, 'revision': revision, 'values': data}

            def save_import(self, name, content):
                self.imported = (name, content)
                return {'instance': name}

        module = SimpleNamespace(ConfigService=FakeConfigService)
        compat.patch_ap_module(module)
        return FakeConfigService(), FakeConfigService

    def test_patch_with_staticmethod_sync_does_not_raise(self):
        svc, cls = self.make_service('static')
        result = svc.patch('ap', None, [{'path': 'Main.Scheduler.Enable', 'value': True}])
        self.assertIs(result['values']['Main']['Scheduler']['Enable'], True)
        self.assertEqual(result['values']['Main']['Scheduler']['EnableRecord'], self.WHOLE_SECOND)
        self.assertIsInstance(inspect.getattr_static(cls, '_sync_record_time'), staticmethod)

    def test_patch_with_instance_method_sync_still_works(self):
        svc, _ = self.make_service('instance')
        result = svc.patch('ap', None, [{'path': 'Main.Scheduler.Enable', 'value': True}])
        self.assertEqual(result['values']['Main']['Scheduler']['EnableRecord'], self.WHOLE_SECOND)

    def test_patch_sanitizes_changes_positional_and_object(self):
        svc, _ = self.make_service('static')
        changes = [
            {'path': 'Main.Campaign.Record', 'value': '2026-01-01T00:00:00.999999'},
            SimpleNamespace(path='Main.Emotion.Fleet1Value', value=-5),
        ]
        result = svc.patch('ap', None, changes)
        values = result['values']['Main']
        self.assertEqual(values['Campaign']['Record'], '2026-01-01 00:00:00')
        self.assertEqual(values['Emotion']['Fleet1Value'], 0)

    def test_legacy_hyphen_backend_names_are_canonicalized(self):
        sanitize = compat._sanitize_value
        for field in ('Serial', 'ControlMethod', 'ScreenshotMethod'):
            for legacy in ('azurpilot-android', ' AzurPilot-Android ', 'azurpilot_android'):
                self.assertEqual(sanitize(f'Alas.Emulator.{field}', legacy, None), 'azurpilot_android')
        self.assertEqual(sanitize('Alas.Emulator.PackageName', 'azurpilot-android', None), 'azurpilot-android')
        self.assertEqual(sanitize('Alas.Emulator.Serial', '127.0.0.1:5555', None), '127.0.0.1:5555')
    def test_save_import_sanitizes_content(self):
        svc, _ = self.make_service('static')
        content = json.dumps({'Main': {'Campaign': {'Record': '2026-01-01T00:00:00.5'}}})
        svc.save_import('ap', content)
        self.assertIn('2026-01-01 00:00:00', svc.imported[1])
        self.assertNotIn('.5', svc.imported[1])


if __name__ == '__main__':
    unittest.main()
