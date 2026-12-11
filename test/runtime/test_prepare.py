"""Checks production defaults applied when preparing the Android runtime."""

import ast
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('prepare', Path(__file__).resolve().parents[2] / 'runtime/prepare.py')
prepare = importlib.util.module_from_spec(spec)
spec.loader.exec_module(prepare)


class OcrDefaultsTest(unittest.TestCase):
    def test_default_disabled_without_removing_explicit_debug_option(self):
        source = '''import os
class AlOcr:
    def __init__(self, *, save_debug_images=True):
        self.save_debug_images = save_debug_images
        self.model = RecOnlyOCR(params=params)
debug = AlOcr(save_debug_images=True)
'''
        result = ast.parse(prepare.transform('module/ocr/al_ocr.py', source))
        constructor = next(node for node in ast.walk(result) if isinstance(node, ast.FunctionDef))
        self.assertIs(constructor.args.kw_defaults[0].value, False)
        explicit = next(node for node in ast.walk(result) if isinstance(node, ast.keyword))
        self.assertIs(explicit.value.value, True)

    def test_upstream_default_already_disabled(self):
        source = 'import os\nclass AlOcr:\n    def __init__(self, *, save_debug_images=False):\n        self.model = RecOnlyOCR(params=params)\n'
        result = prepare.transform('module/ocr/al_ocr.py', source)
        self.assertIn('save_debug_images=False', result)


if __name__ == '__main__':
    unittest.main()
