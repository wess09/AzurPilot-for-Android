"""验证 Android 宿主从部署配置读取回环连接地址，拒绝 0.0.0.0 且不泄露口令。

Verifies loopback-only endpoint reading, rejection of 0.0.0.0 / non-loopback hosts,
and password isolation.
"""

import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

try:
    import yaml  # noqa: F401
    HAS_YAML = True
except ImportError:
    HAS_YAML = False

spec = importlib.util.spec_from_file_location(
    'android_host',
    Path(__file__).resolve().parents[2] / 'runtime/overlays/android_host.py',
)
host = importlib.util.module_from_spec(spec)
spec.loader.exec_module(host)


@unittest.skipUnless(HAS_YAML, 'Requires PyYAML')
class ConnectionConfigTest(unittest.TestCase):
    """验证自定义端口、纯回环边界与无效配置拒绝。"""

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        (self.root / 'config').mkdir()

    def write_config(self, bind='127.0.0.1', port=25560, tls=False):
        (self.root / 'config/deploy.yaml').write_text(
            f'Deploy:\n  Webui:\n    WebuiHost: "{bind}"\n    WebuiPort: {port}\n'
            '    Password: "test # password: with quotes"\n'
            + ('    WebuiSSLKey: key.pem\n    WebuiSSLCert: cert.pem\n' if tls else ''),
            encoding='utf-8',
        )

    def test_loopback_port_and_no_password_exposure(self):
        self.write_config('127.0.0.1', 25560)
        result = host.connection_config(self.root)
        self.assertEqual(result, {'host': '127.0.0.1', 'port': 25560, 'tls': False})
        self.assertNotIn('password', json.dumps(result).lower())

    def test_ipv6_loopback_and_tls(self):
        self.write_config('::1', 25600, tls=True)
        self.assertEqual(
            host.connection_config(self.root),
            {'host': '[::1]', 'port': 25600, 'tls': True},
        )

    def test_non_loopback_including_zero_wildcard_is_rejected(self):
        for forbidden in ('0.0.0.0', '::', '192.0.2.1', '192.168.1.4'):
            with self.subTest(bind=forbidden):
                self.write_config(forbidden)
                with self.assertRaises(ValueError):
                    host.connection_config(self.root)

    @patch.dict('os.environ', {'AZURPILOT_ANDROID_LAN': '1'})
    def test_lan_requires_password_and_host_still_uses_loopback(self):
        self.write_config('0.0.0.0')
        self.assertEqual(host.connection_config(self.root), {
            'host': '127.0.0.1', 'port': 25560, 'tls': False,
        })
        path = self.root / 'config/deploy.yaml'
        path.write_text('Deploy:\n  Webui:\n    WebuiHost: 0.0.0.0\n    Password: null\n')
        with self.assertRaises(ValueError):
            host.connection_config(self.root)

    def test_password_comes_from_yaml(self):
        self.write_config()
        (self.root / 'password.txt').write_text('stale password', encoding='utf-8')
        self.assertEqual(host.read_password(self.root), 'test # password: with quotes')

    def test_invalid_ports_are_rejected(self):
        for port in (0, -1, 65536):
            with self.subTest(port=port):
                self.write_config(port=port)
                with self.assertRaises(ValueError):
                    host.connection_config(self.root)


if __name__ == '__main__':
    unittest.main()
