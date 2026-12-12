"""验证 OCR 模型暂存进 Runtime 归档的哈希校验与路径安全。"""

import hashlib
import importlib.util
import json
from pathlib import Path
import tarfile
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location(
    'stage_ocr_models', REPO / 'runtime/build/stage-ocr-models.py'
)
stage_ocr_models = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(stage_ocr_models)
VERIFY_SPEC = importlib.util.spec_from_file_location(
    'verify_ocr_assets', REPO / 'tools/android/verify_ocr_assets.py'
)
verify_ocr_assets = importlib.util.module_from_spec(VERIFY_SPEC)
VERIFY_SPEC.loader.exec_module(verify_ocr_assets)


class StageOcrModelsTest(unittest.TestCase):
    def test_stages_manifest_models_and_manifest_copy(self):
        with tempfile.TemporaryDirectory() as temporary:
            base = Path(temporary)
            assets = base / 'ocr'
            (assets / 'mnn').mkdir(parents=True)
            models = []
            for index in range(6):
                payload = bytes([index]) * (64 + index)
                weight = assets / f'mnn/model-{index}.mnn'
                weight.write_bytes(payload)
                models.append({
                    'sha256': hashlib.sha256(payload).hexdigest(),
                    'mnn': {'asset': f'mnn/model-{index}.mnn',
                            'sha256': hashlib.sha256(payload).hexdigest()},
                })
            manifest = {'version': 2, 'models': models}
            (assets / 'manifest.json').write_text(json.dumps(manifest), encoding='utf-8')

            rootfs = base / 'rootfs'
            (rootfs / 'opt/azurpilot').mkdir(parents=True)
            report = stage_ocr_models.stage(rootfs, assets)

            self.assertEqual(len(report['staged']), 6)
            self.assertEqual(report['total_bytes'],
                             sum(64 + index for index in range(6)))
            for index, item in enumerate(report['staged']):
                target = rootfs / 'ocr-models' / f'mnn/model-{index}.mnn'
                self.assertTrue(target.is_file())
                self.assertEqual(hashlib.sha256(target.read_bytes()).hexdigest(),
                                 item['sha256'])
            self.assertEqual((rootfs / 'ocr-models/manifest.json').read_text(encoding='utf-8'),
                             json.dumps(manifest))

            def verify_archive(prefix):
                archive = base / 'rootfs.tar.xz'
                with tarfile.open(archive, 'w:xz') as bundle:
                    bundle.add(rootfs, arcname=prefix)
                verify_ocr_assets.verify_runtime_archive(archive, assets / 'manifest.json')

            (rootfs / 'opt/azurpilot/node_modules/.bin').mkdir(parents=True)
            verify_archive('')  # ocr-models/...
            verify_archive('.')  # tar -C "$ROOTFS_DIR" -cJf ... .
            raw = rootfs / 'opt/azurpilot/weights.bin'
            raw.write_bytes(b'raw')
            with self.assertRaisesRegex(ValueError, 'Raw OCR weights'):
                verify_archive('.')
            raw.unlink()
            target = rootfs / 'ocr-models/mnn/model-0.mnn'
            target.write_bytes(b'corrupt')
            with self.assertRaisesRegex(ValueError, 'checksum mismatch'):
                verify_archive('.')
            target.unlink()
            with self.assertRaisesRegex(ValueError, 'Missing merged OCR model'):
                verify_archive('.')

    def test_rejects_checksum_mismatch_and_escaping_assets(self):
        with tempfile.TemporaryDirectory() as temporary:
            base = Path(temporary)
            assets = base / 'ocr'
            (assets / 'mnn').mkdir(parents=True)
            (assets / 'mnn/weights.mnn').write_bytes(b'weights')

            def manifest_for(asset):
                return {'version': 2, 'models': [
                    {'sha256': '0' * 64,
                     'mnn': {'asset': asset if index == 0 else f'mnn/ok-{index}.mnn',
                             'sha256': 'f' * 64 if index == 0 else 'a' * 64}}
                    for index in range(6)
                ]}

            for index in range(1, 6):
                (assets / f'mnn/ok-{index}.mnn').write_bytes(b'ok')

            (assets / 'manifest.json').write_text(
                json.dumps(manifest_for('mnn/weights.mnn')), encoding='utf-8')
            rootfs = base / 'rootfs'
            rootfs.mkdir()
            with self.assertRaisesRegex(ValueError, 'checksum mismatch'):
                stage_ocr_models.stage(rootfs, assets)

            (assets / 'manifest.json').write_text(
                json.dumps(manifest_for('../../escape.mnn')), encoding='utf-8')
            with self.assertRaisesRegex(ValueError, 'escapes'):
                stage_ocr_models.stage(rootfs, assets)
            self.assertEqual(list(rootfs.iterdir()), [])

    def test_rejects_incomplete_manifest(self):
        with tempfile.TemporaryDirectory() as temporary:
            base = Path(temporary)
            assets = base / 'ocr'
            assets.mkdir()
            (assets / 'manifest.json').write_text(
                json.dumps({'version': 2, 'models': []}), encoding='utf-8')
            rootfs = base / 'rootfs'
            rootfs.mkdir()
            with self.assertRaisesRegex(ValueError, 'format 2'):
                stage_ocr_models.stage(rootfs, assets)


if __name__ == '__main__':
    unittest.main()
