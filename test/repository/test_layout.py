"""验证源码模块边界与构建输入路径。 / Verify source module boundaries and build input paths."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


class RepositoryLayoutTest(unittest.TestCase):
    """防止重新引入旧项目壳与包名路径包装。 / Prevent reintroducing project shells and package-path wrappers."""

    def test_only_four_source_modules(self):
        self.assertEqual({p.name for p in (ROOT / 'src').iterdir()}, {'ui', 'core', 'coreml', 'coredevice'})

    def test_production_sources_are_flat_by_capability(self):
        for name in ['src/core/runtime/RuntimeProcess.kt', 'src/core/communication/WebSocketClient.kt',
                     'src/coreml/MnnEngine.kt', 'src/coredevice/accessibility/AccessibilityHelperService.kt',
                     'src/ui/android/MainActivity.kt']:
            self.assertTrue((ROOT / name).is_file(), name)
        for path in (ROOT / 'src').rglob('*'):
            self.assertNotIn('kotlin/com/azurpilot/ghio', path.as_posix())
            self.assertNotEqual(path.suffix, '.kts', str(path))
            self.assertFalse(path.is_file() and (path.name.startswith('test_') or path.name.endswith('Test.kt')), str(path))

    def test_build_input_roots_exist(self):
        for build in (ROOT / 'tools/build/android').glob('*/build.gradle.kts'):
            text = build.read_text(encoding='utf-8')
            for entry in re.findall(r'(?:repositoryRoot\.resolve|rootProject\.file)\("((?:\.\./)*src/[^"]+)"\)', text):
                if '$' in entry:
                    continue
                relative = entry.removeprefix('../../../')
                self.assertTrue((ROOT / relative).exists(), f'{build}: {entry}')

    def test_server_is_not_embedded(self):
        self.assertFalse((ROOT / 'server').exists())
        self.assertFalse((ROOT / 'app').exists())
        self.assertFalse((ROOT / 'rootfs').exists())


if __name__ == '__main__':
    unittest.main()
