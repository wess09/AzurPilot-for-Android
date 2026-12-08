"""用于 CI（rootfs.yml）直接运行的本地事务热更新回归验证。

Runs in guest during build-azurpilot.sh to verify git+npm transaction rollback & recovery.
"""

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading
from types import ModuleType, SimpleNamespace
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
OVERLAYS = ROOT / 'runtime/overlays'
spec = importlib.util.spec_from_file_location('update_adapter', OVERLAYS / 'android_update.py')
adapter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(adapter)


def fingerprint(directory):
    return hashlib.sha256((directory / 'build.js').read_bytes()).hexdigest()


def npm_command():
    if os.name != 'nt':
        return [shutil.which('npm')]
    node = Path(shutil.which('node'))
    return [str(node), str(node.parent / 'node_modules/npm/bin/npm-cli.js')]


class ServiceContract:
    def __init__(self, root=None, updater=None):
        self.root = Path(root or '.')
        self._ls_remote_cache = None
        self.updater = updater

    def _read_state(self):
        try:
            return json.loads((self.root / adapter.STATE_FILE).read_text(encoding='utf-8'))
        except FileNotFoundError:
            return {}

    def _phase(self, phase):
        state = self._read_state()
        adapter.write_json(self.root / adapter.STATE_FILE, {'phase': phase, 'target': state.get('target')})

    def status(self):
        return {'legacy': True}


@unittest.skipUnless(all(shutil.which(tool) for tool in ('git', 'node', 'npm')), 'Requires Git, Node.js, and npm')
class LocalUpdateTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name).resolve()
        self.origin = self.base / 'origin'
        self.root = self.base / 'azurpilot'
        self.origin.mkdir()
        adapter.git(self.origin, 'init', '-b', 'dev')
        adapter.git(self.origin, 'config', 'user.name', 'Update test')
        adapter.git(self.origin, 'config', 'user.email', 'update@example.test')
        frontend = self.origin / 'frontend'
        frontend.mkdir()
        (self.origin / '.gitignore').write_text('frontend/dist/\nfrontend/node_modules/\nconfig/\n')
        (self.origin / 'uv.lock').write_text('locked Python environment\n')
        (frontend / 'package.json').write_text(
            json.dumps({'name': 'update-test', 'version': '1.0.0', 'scripts': {'build': 'node build.js'}})
        )
        (frontend / 'package-lock.json').write_text(
            json.dumps({
                'name': 'update-test',
                'version': '1.0.0',
                'lockfileVersion': 3,
                'packages': {'': {'name': 'update-test', 'version': '1.0.0'}},
            })
        )
        self.write_builder('old')
        adapter.git(self.origin, 'add', '.')
        adapter.git(self.origin, 'commit', '-m', 'old source')
        self.old = adapter.git(self.origin, 'rev-parse', 'HEAD')
        adapter.git(self.base, 'clone', '--no-hardlinks', str(self.origin), str(self.root))
        (self.root / 'config').mkdir()
        (self.root / 'config/account.db').write_bytes(b'user database')
        self.manifest = {
            'azurpilot_commit': self.old,
            'azurpilot_repo': str(self.origin),
            'azurpilot_branch': 'dev',
            'hot_update_mode': 'local',
            'rootfs_version': 'factory-image-1234567890',
        }
        adapter.write_json(self.root / 'BUILD_MANIFEST', self.manifest)

        def install_dependencies(cmd, directory, flags, method):
            subprocess.run([*cmd, method, '--no-audit', '--no-fund'], cwd=directory, check=True, capture_output=True, **flags)

        self.frontend = SimpleNamespace(
            source_fingerprint=fingerprint,
            npm_command=npm_command,
            _install_dependencies=install_dependencies,
            _ensure_dependencies=lambda cmd, directory, flags: install_dependencies(cmd, directory, flags, 'ci'),
            android_manifest=lambda root: json.loads((root / 'BUILD_MANIFEST').read_text(encoding='utf-8')),
        )
        adapter.build_frontend(self.frontend, self.root)
        self.state = SimpleNamespace(
            restart_lock=threading.RLock(),
            _restart_requested=False,
            restart_event=threading.Event(),
            dependency_sync_event=threading.Event(),
        )
        self.cleanup = unittest.mock.Mock(return_value=True)
        self.modules = {
            'module.runtime.setting': SimpleNamespace(
                State=self.state,
                mark_dependency_sync_pending=lambda: (self.root / 'config/webui-dependency-sync-pending').write_text('pending'),
            ),
            'module.runtime.startup_memory': SimpleNamespace(mark_update_restart=lambda: None),
            'module.runtime.process_manager': SimpleNamespace(
                ProcessManager=SimpleNamespace(running_instances=lambda: [SimpleNamespace(config_name='ap')])
            ),
            'module.api.lifecycle': SimpleNamespace(clearup=self.cleanup),
        }
        service_module = SimpleNamespace(
            AndroidUpdateService=ServiceContract,
            frontend_deploy=self.frontend,
            logger=SimpleNamespace(exception=lambda *args: None),
            atomic_write=lambda name, body: (self.root / name).write_text(body),
        )
        adapter.patch_service(service_module)
        self.service = service_module.AndroidUpdateService(self.root)
        self.write_builder('new')
        adapter.git(self.origin, 'add', '.')
        adapter.git(self.origin, 'commit', '-m', 'new source')
        self.target = adapter.git(self.origin, 'rev-parse', 'HEAD')

    def write_builder(self, value):
        (self.origin / 'frontend/build.js').write_text(
            "const fs = require('fs'); const path = require('path');\n"
            "const dir = process.argv[process.argv.indexOf('--outDir') + 1];\n"
            "fs.mkdirSync(dir, {recursive: true});\n"
            f"fs.writeFileSync(path.join(dir, 'index.html'), '{value}');\n"
        )

    def run_update(self):
        adapter.write_json(self.root / adapter.STATE_FILE, {'phase': 'git', 'target': self.target})
        with patch.dict(sys.modules, self.modules):
            self.service._run(self.target)
        return self.service._read_state()

    def test_success_uses_target_not_manifest_commit(self):
        status = self.service.status()
        self.assertTrue(status['available'])
        self.assertTrue(status['localBuild'])
        self.assertTrue(status['distReady'])
        self.assertEqual(self.run_update()['result'], 'updated')
        self.assertEqual(adapter.git(self.root, 'rev-parse', 'HEAD'), self.target)
        self.assertEqual((self.root / 'frontend/dist/index.html').read_text(), 'new')
        self.assertEqual((self.root / 'config/reloadalas').read_text(), 'ap\n')
        self.assertTrue(self.state.restart_event.is_set())
        self.assertFalse((self.root / adapter.JOURNAL_FILE).exists())

    def test_lock_change_requires_full_runtime(self):
        (self.origin / 'uv.lock').write_text('different dependencies\n')
        adapter.git(self.origin, 'add', '.')
        adapter.git(self.origin, 'commit', '-m', 'changed lock')
        self.target = adapter.git(self.origin, 'rev-parse', 'HEAD')
        self.assertTrue(self.run_update()['requiresRuntimeUpdate'])

    def test_legacy_runtime_reports_no_local_build(self):
        self.manifest.pop('hot_update_mode')
        adapter.write_json(self.root / 'BUILD_MANIFEST', self.manifest)
        status = self.service.status()
        self.assertTrue(status['legacy'])
        self.assertFalse(status['localBuild'])


class ImportAdapterTest(unittest.TestCase):
    def test_install_is_idempotent(self):
        before = list(sys.meta_path)
        try:
            adapter.install()
            adapter.install()
            self.assertEqual(sum(getattr(item, '_android_update_adapter', False) for item in sys.meta_path), 1)
        finally:
            sys.meta_path[:] = before

    def test_old_frontend_delegates(self):
        module = ModuleType('frontend_fixture')
        module.ensure_frontend = unittest.mock.Mock()
        original = module.ensure_frontend
        adapter.patch_frontend(module)
        with tempfile.TemporaryDirectory() as directory:
            module.ensure_frontend(directory)
            original.assert_called_once_with(Path(directory))


if __name__ == '__main__':
    unittest.main()
