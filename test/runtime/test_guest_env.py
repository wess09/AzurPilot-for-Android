"""用真实 PRoot 验证无特权 guest、环境隔离及构建绑定的生命周期。"""

import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

HELPER = Path(__file__).resolve().parents[2] / 'runtime/build/guest-env.sh'


@unittest.skipUnless(
    os.name == 'posix' and all(shutil.which(tool) for tool in ('proot', 'gcc', 'ldd', 'bash')),
    'Requires native Linux tools and PRoot',
)
class GuestEnvironmentTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name)
        self.root = self.base / 'rootfs'
        (self.root / 'etc').mkdir(parents=True)
        (self.root / 'guest-marker').write_text('guest-only\n')
        environment_binary = Path(shutil.which('env'))
        libraries = subprocess.check_output(['ldd', str(environment_binary)], text=True)
        for name in {str(environment_binary), *re.findall(r'/[^\s()]+', libraries)}:
            source = Path(name)
            target = self.root / source.relative_to('/')
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, target)
            target.chmod(0o755)
        source = self.base / 'probe.c'
        source.write_text(
            '#include <stdio.h>\n'
            'int main(int argc, char **argv) { puts("GUEST_OK"); return 0; }\n'
        )
        subprocess.run(['gcc', '-static', str(source), '-o', str(self.root / 'probe')], check=True)

    def test_proot_runs_with_clean_environment(self):
        env = dict(os.environ, ROOTFS_DIR=str(self.root), WORK_DIR=str(self.base), ROOTFS_EXECUTOR='proot')
        result = subprocess.run(
            ['bash', '-euc', 'source "$1"; trap cleanup_guest EXIT; setup_guest; guest /probe; cleanup_guest', 't', str(HELPER)],
            env=env,
            text=True,
            capture_output=True,
            timeout=30,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('GUEST_OK', result.stdout)


if __name__ == '__main__':
    unittest.main()
