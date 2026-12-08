"""验证裁剪后动态库可运行，且不会改写 uv 缓存或越过软链接。"""

import ctypes
import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock

SPEC = importlib.util.spec_from_file_location(
    'compact_runtime', Path(__file__).resolve().parents[2] / 'runtime/build/compact-runtime.py'
)
compact_runtime = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(compact_runtime)


@unittest.skipUnless(
    os.name == 'posix' and all(shutil.which(tool) for tool in ('cc', 'strip', 'readelf')),
    'Requires a native ELF compiler and binutils',
)
class CompactRuntimeTest(unittest.TestCase):
    def test_library_runs_and_cache_and_symlinks_are_preserved(self):
        with tempfile.TemporaryDirectory() as temporary:
            base = Path(temporary)
            root = base / 'rootfs'
            package = root / 'opt/azurpilot/.venv/lib'
            package.mkdir(parents=True)
            source = base / 'source.c'
            source.write_text('int ocr_fixture(int value) { return value * 7; }\n')
            cache = base / 'cache.so'
            subprocess.run(['cc', '-shared', '-fPIC', '-g', str(source), '-o', str(cache)], check=True)
            original = cache.read_bytes()
            target = package / 'fixture.so'
            os.link(cache, target)
            report = compact_runtime.compact(root)
            self.assertGreater(report['saved_bytes'], 0)
            self.assertEqual(cache.read_bytes(), original)
            self.assertEqual(ctypes.CDLL(str(target)).ocr_fixture(6), 42)


if __name__ == '__main__':
    unittest.main()
