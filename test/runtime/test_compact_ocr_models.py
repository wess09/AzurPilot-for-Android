"""验证 KServe 改造与无权重 OCR 模型清理及 .runtime-contract.json 生成。

Verifies runtime/prepare.py transformations and KServe OCR model compaction/contract output.
"""

import hashlib
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
PREPARE_SPEC = importlib.util.spec_from_file_location('prepare', ROOT / 'runtime/prepare.py')
prepare_mod = importlib.util.module_from_spec(PREPARE_SPEC)
PREPARE_SPEC.loader.exec_module(prepare_mod)

COMPACT_SPEC = importlib.util.spec_from_file_location(
    'compact_ocr', ROOT / 'runtime/build/compact-ocr-models.py'
)
compact_ocr = importlib.util.module_from_spec(COMPACT_SPEC)
COMPACT_SPEC.loader.exec_module(compact_ocr)


class CompactOcrAndPrepareTest(unittest.TestCase):
    def fixture(self, root: Path):
        folder = root / 'opt/azurpilot/bin/ocr_models'
        folder.mkdir(parents=True)
        models = []
        for index in range(6):
            data = f'weights-{index}'.encode()
            (folder / f'model{index}.onnx').write_bytes(data)
            models.append({'asset': f'models/model{index}.onnx', 'sha256': hashlib.sha256(data).hexdigest()})
        (folder / 'dict.txt').write_text('characters', encoding='utf-8')
        (folder / 'unused.bin').write_bytes(b'NCNN')
        (root / 'opt/azurpilot/uv.lock').write_text('locked', encoding='utf-8')
        (folder / 'host-models.json').write_text('{"protocol":"kserve-v2"}', encoding='utf-8')
        return {'version': 2, 'models': models}, folder

    def test_weights_removed_contract_and_dictionary_written(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            manifest, folder = self.fixture(root)
            report = compact_ocr.compact(root, manifest)
            self.assertEqual(report['removed_bytes'], 6 * len(b'weights-0') + 4)
            self.assertFalse((folder / 'unused.bin').exists())
            self.assertFalse((folder / 'model0.onnx').exists())
            self.assertEqual((folder / 'dict.txt').read_text(encoding='utf-8'), 'characters')
            contract = json.loads((root / 'opt/azurpilot/.runtime-contract.json').read_text(encoding='utf-8'))
            self.assertEqual(contract['format'], 1)
            self.assertEqual(contract['inference'], 'kserve-v2')

    def test_changed_active_model_fails_before_deletion(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            manifest, folder = self.fixture(root)
            (folder / 'model5.onnx').write_bytes(b'changed')
            with self.assertRaisesRegex(ValueError, 'AP model changed'):
                compact_ocr.compact(root, manifest)
            self.assertEqual((folder / 'model0.onnx').read_bytes(), b'weights-0')
            self.assertTrue((folder / 'unused.bin').exists())

    def test_prepare_writes_kserve_client_and_catalogue(self):
        with tempfile.TemporaryDirectory() as temp:
            base = Path(temp)
            ap = base / 'ap'
            site = base / 'site'
            (ap / 'module/ocr').mkdir(parents=True)
            (ap / 'bin/ocr_models').mkdir(parents=True)
            for name in ('utils/typings.py', 'inference_engine/base.py', 'config.yaml', 'main.py'):
                target = site / 'rapidocr' / name
                target.parent.mkdir(parents=True, exist_ok=True)
            (site / 'rapidocr/utils/typings.py').write_text('class EngineType(Enum):\n    ONNXRUNTIME = "onnxruntime"\n', encoding='utf-8')
            (site / 'rapidocr/inference_engine/base.py').write_text(
                'def get_engine(engine_type: EngineType):\n    pass\n', encoding='utf-8'
            )
            (site / 'rapidocr/config.yaml').write_text(
                '    mnn: {}\n', encoding='utf-8',
            )
            (site / 'rapidocr/main.py').write_text(
                'self.text_cls = TextClassifier(cfg.Cls)\n',
                encoding='utf-8',
            )
            (ap / 'module/ocr/al_ocr.py').write_text(
                'import os\nbackend = settings.backend\nocr = RapidOCR(params=params)\n', encoding='utf-8'
            )
            (ap / 'uv.lock').write_text('locked', encoding='utf-8')
            manifest = {'models': [{'asset': 'models/det/a.onnx', 'sha256': 'abc'}]}
            prepare_mod.prepare(ap, site, manifest)
            self.assertTrue((ap / 'module/ocr/inference_client.py').is_file())
            catalogue = json.loads((ap / 'bin/ocr_models/host-models.json').read_text(encoding='utf-8'))
            self.assertEqual(catalogue['protocol'], 'kserve-v2')
            self.assertIn('det/a.onnx', catalogue['models'])


if __name__ == '__main__':
    unittest.main()
