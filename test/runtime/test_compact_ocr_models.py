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

    def test_removes_onnxruntime_examples_in_both_venv_layouts(self):
        for layout in ('opt/azurpilot/.venv', 'opt/azurpilot-venv'):
            with self.subTest(layout=layout), tempfile.TemporaryDirectory() as temp:
                root = Path(temp)
                manifest, _ = self.fixture(root)
                datasets = root / layout / 'lib/python3.14/site-packages/onnxruntime/datasets'
                datasets.mkdir(parents=True)
                (datasets / '__init__.py').touch()
                for name in ('logreg_iris.onnx', 'mul_1.onnx', 'sigmoid.onnx'):
                    (datasets / name).write_bytes(b'example')
                compact_ocr.compact(root, manifest)
                self.assertEqual(list(datasets.iterdir()), [datasets / '__init__.py'])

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
            # prepare() 会改写截图间隔默认值（5f8dd09 起的契约校验）：args.json 是
            # {'value': x} 对象，template.json 是直接值，两处结构不同必须分开造。
            # prepare() rewrites the screenshot interval defaults (contract check since
            # 5f8dd09): args.json nests values in {'value': x}, template.json stores them
            # directly, so the two fixtures must be built separately.
            (ap / 'module/config/argument').mkdir(parents=True)
            (ap / 'module/config/argument/args.json').write_text(
                json.dumps({'Emulator': {'Optimization': {
                    'ScreenshotInterval': {'value': 0.3},
                    'CombatScreenshotInterval': {'value': 1.0},
                }}}),
                encoding='utf-8',
            )
            (ap / 'config').mkdir(parents=True)
            (ap / 'config/template.json').write_text(
                json.dumps({'Emulator': {'Optimization': {
                    'ScreenshotInterval': 0.3,
                    'CombatScreenshotInterval': 1.0,
                }}}),
                encoding='utf-8',
            )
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
                # 满足 5f8dd09 的契约：save_debug_images 默认参数必须恰好出现一次，
                # backend 与 OCR 创建点保持原有接口。Satisfy the contract added in
                # 5f8dd09: exactly one save_debug_images default, plus the original
                # backend / OCR creation interfaces.
                'import os\n'
                'class AlOcr:\n'
                '    def __init__(self, *, save_debug_images=True):\n'
                '        self.save_debug_images = save_debug_images\n'
                'backend = settings.backend\n'
                'ocr = RapidOCR(params=params)\n',
                encoding='utf-8',
            )
            (ap / 'uv.lock').write_text('locked', encoding='utf-8')
            manifest = {'models': [{'asset': 'models/det/a.onnx', 'sha256': 'abc'}]}
            prepare_mod.prepare(ap, site, manifest)
            self.assertTrue((ap / 'module/ocr/inference_client.py').is_file())
            args = json.loads((ap / 'module/config/argument/args.json').read_text(encoding='utf-8'))
            self.assertEqual(args['Emulator']['Optimization']['ScreenshotInterval']['value'], 0.01)
            self.assertEqual(args['Emulator']['Optimization']['CombatScreenshotInterval']['value'], 0.3)
            template = json.loads((ap / 'config/template.json').read_text(encoding='utf-8'))
            self.assertEqual(template['Emulator']['Optimization']['ScreenshotInterval'], 0.01)
            self.assertEqual(template['Emulator']['Optimization']['CombatScreenshotInterval'], 0.3)
            catalogue = json.loads((ap / 'bin/ocr_models/host-models.json').read_text(encoding='utf-8'))
            self.assertEqual(catalogue['protocol'], 'kserve-v2')
            self.assertIn('det/a.onnx', catalogue['models'])


if __name__ == '__main__':
    unittest.main()
