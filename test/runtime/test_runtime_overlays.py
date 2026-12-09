"""验证 Android 后台校时、主屏桥、/proc 进程枚举、热更事务与构建裁剪脚本。"""

import importlib.util
from io import BytesIO
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from types import ModuleType, SimpleNamespace
import unittest
from unittest.mock import MagicMock, Mock, patch

ROOT = Path(__file__).resolve().parents[2]
OVERLAYS = ROOT / 'runtime/overlays'

try:
    import numpy as np  # noqa: F401
    HAS_NUMPY = True
except ImportError:
    HAS_NUMPY = False

try:
    import psutil  # noqa: F401
    HAS_PSUTIL = True
except ImportError:
    HAS_PSUTIL = False


def load_overlay(name: str):
    spec = importlib.util.spec_from_file_location(name, OVERLAYS / f'{name}.py')
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


ntp_adapter = load_overlay('android_ntp')
primary_adapter = load_overlay('android_primary_display')
process_compat = load_overlay('android_process_compat') if HAS_PSUTIL else None
update_adapter = load_overlay('android_update')


class NtpAndOverlayWiringTest(unittest.TestCase):
    def test_packaging_references_overlays_without_legacy_android_ocr(self):
        build_sh = (ROOT / 'runtime/build/build-azurpilot.sh').read_text(encoding='utf-8')
        self.assertIn('android_ntp.py', build_sh)
        self.assertNotIn('android_ocr.py', build_sh)
        self.assertIn('NTP_ADAPTER_OK', build_sh)
        # 上游更新方式一旦改名，构建期必须失败而不是静默退回 Git 通道。
        # Build must fail when the upstream update method is renamed, not silently fall back.
        self.assertIn('MIRRORCHYAN_OK', build_sh)
        gradle_text = (ROOT / 'tools/build/android/app/build.gradle.kts').read_text(encoding='utf-8')
        runtime_mgr = (ROOT / 'src/core/manage/RuntimeManager.kt').read_text(encoding='utf-8')
        self.assertTrue('android_host.py' in runtime_mgr or 'syncRuntimeAssets' in gradle_text)


@unittest.skipUnless(
    bool(os.environ.get('AZURPILOT_SOURCE') or (ROOT / 'tools/.cache/azurpilot-api/module/config/time_source.py').is_file()),
    'Requires upstream time_source.py fixture',
)
class TestAsyncNtp(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        base = Path(os.environ.get('AZURPILOT_SOURCE') or (ROOT / 'tools/.cache/azurpilot-api'))
        spec = importlib.util.spec_from_file_location('ntp_core_fixture', base / 'module/config/time_source.py')
        cls.core = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cls.core)
        ntp_adapter.patch_module(cls.core)

    def test_disabled_never_starts_thread(self):
        source = self.core.NetworkTimeSource()
        with patch.dict(os.environ, {'AZURPILOT_NTP_DISABLE': '1'}):
            source._query_server = Mock()
            self.assertAlmostEqual(source.timestamp(), time.time(), delta=0.1)
            source._query_server.assert_not_called()


@unittest.skipUnless(HAS_NUMPY, 'Requires numpy')
class PrimaryDisplayTest(unittest.TestCase):
    def setUp(self):
        self.game = 'com.bilibili.azurlane'
        self.errors = SimpleNamespace(
            GameNotRunningError=type('GameNotRunningError', (Exception,), {}),
            ScriptError=type('ScriptError', (Exception,), {}),
        )
        patches = [
            patch.dict(
                sys.modules,
                {
                    'module.exception': self.errors,
                    'module.config.server': SimpleNamespace(DICT_PACKAGE_TO_ACTIVITY={self.game: 'game.Main'}),
                },
            ),
            patch.dict(os.environ, {primary_adapter.SOCKET_ENV: 'test.primary.v1'}),
        ]
        for override in patches:
            override.start()
            self.addCleanup(override.stop)

    def test_invalid_dimensions_fail_before_reshape(self):
        sock = MagicMock()
        sock.__enter__.return_value = sock
        reply = {'ok': True, 'width': 720, 'height': 1280, 'channels': 3, 'length': 1280 * 720 * 3}
        sock.makefile.return_value = BytesIO(json.dumps(reply).encode() + b'\nshort')
        with patch.object(primary_adapter.socket, 'AF_UNIX', 1, create=True), patch.object(
            primary_adapter.socket, 'socket', return_value=sock
        ):
            with self.assertRaises(primary_adapter.PrimaryDisplayError):
                primary_adapter.call('screencap', package=self.game)


@unittest.skipUnless(HAS_PSUTIL, 'Requires psutil')
class ProcChildrenTest(unittest.TestCase):
    def test_permission_failure_uses_proc_fallback(self):
        original = psutil.Process.children
        try:
            with patch.object(psutil.Process, 'children', side_effect=psutil.AccessDenied(pid=os.getpid())):
                process_compat.install()
                with patch.object(process_compat, 'proc_children', return_value=[os.getpid()]) as fallback:
                    result = psutil.Process().children(recursive=True)
                    self.assertEqual([child.pid for child in result], [os.getpid()])
                    fallback.assert_called_once_with(os.getpid(), True)
        finally:
            psutil.Process.children = original


@unittest.skipUnless(all(shutil.which(t) for t in ('git', 'node', 'npm')), 'Requires git/node/npm')
class LocalUpdateTest(unittest.TestCase):
    def test_recover_clears_interrupted_journal_and_busy_phase(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / 'azurpilot'
            root.mkdir()
            (root / 'config').mkdir()
            update_adapter.write_json(root / update_adapter.STATE_FILE, {'phase': 'dist', 'target': 'a' * 40})
            update_adapter.recover(root)
            state = json.loads((root / update_adapter.STATE_FILE).read_text(encoding='utf-8'))
            self.assertEqual(state['phase'], 'done')
            self.assertEqual(state['result'], 'failed')


if __name__ == '__main__':
    unittest.main()
