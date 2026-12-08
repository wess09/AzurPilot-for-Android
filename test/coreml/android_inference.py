"""通过真实 Android HTTP 服务比对 Python 客户端和参考模型。

Compares the Python client against reference models through the actual Android HTTP service.
"""
import argparse
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time
from types import SimpleNamespace

import numpy as np
import onnxruntime as ort

ROOT = Path(__file__).resolve().parents[2]


def main():
    """凭据仅在测试进程内使用，输出只包含误差。 / Keeps credentials in-process and reports numerical errors only."""
    parser = argparse.ArgumentParser()
    parser.add_argument('--adb', required=True)
    parser.add_argument('--serial', required=True)
    parser.add_argument('--models', type=Path, default=ROOT / 'tools/.cache/azurpilot-api/bin/ocr_models')
    args = parser.parse_args()
    def adb(*command, check=True):
        return subprocess.run([args.adb, '-s', args.serial, *command], capture_output=True, check=check)
    deadline = time.monotonic() + 150
    descriptor = None
    while time.monotonic() < deadline:
        read = adb('shell', 'run-as', 'com.azurpilot.ghio', 'cat', 'no_backup/inference-test.json', check=False)
        if read.returncode == 0:
            descriptor = json.loads(read.stdout); break
        time.sleep(.2)
    if descriptor is None:
        raise RuntimeError('Start the Android externalClient instrumentation test first')
    spec = importlib.util.spec_from_file_location('inference_client', ROOT / 'runtime/client/kserve.py')
    module = importlib.util.module_from_spec(spec); spec.loader.exec_module(module)
    manifest = json.loads((ROOT / 'src/coreml/assets/ocr/manifest.json').read_text(encoding='utf-8'))
    adb('forward', 'tcp:22302', 'tcp:22302')
    os.environ['AZURPILOT_INFERENCE_URL'] = descriptor['address']
    os.environ['AZURPILOT_INFERENCE_TOKEN'] = descriptor['token']
    try:
        results = []
        with tempfile.TemporaryDirectory() as temp:
            ap = Path(temp); catalogue = ap / 'bin/ocr_models/host-models.json'; catalogue.parent.mkdir(parents=True)
            catalogue.write_text(json.dumps({'models': {m['asset'].removeprefix('models/'): {'sha256': m['sha256']} for m in manifest['models']}}))
            for model in manifest['models']:
                relative = model['asset'].removeprefix('models/')
                reference = ort.InferenceSession(str(args.models / relative), providers=['CPUExecutionProvider'])
                client = module.KServeInferSession(SimpleNamespace(model_root_dir=str(ap), model_path=str(ap / 'bin/ocr_models' / relative)))
                for shape in model['mnn']['validated_dynamic_shapes']:
                    values = np.random.default_rng(15).normal(0, .4, shape).astype(np.float32)
                    expected = reference.run(None, {reference.get_inputs()[0].name: values})[0]
                    actual = client(values)
                    assert actual.shape == expected.shape, (relative, actual.shape, expected.shape)
                    error = float(np.max(np.abs(actual - expected)))
                    assert np.isfinite(actual).all() and error < .03, (relative, shape, error)
                    results.append({'model': relative, 'shape': shape, 'max_abs_error': error})
                    print(f'{relative} {shape}: max_abs_error={error:.8f}', flush=True)
        (ROOT / 'tools/.cache/android-model-validation.json').write_text(json.dumps(results, indent=2))
        subprocess.run([args.adb, '-s', args.serial, 'shell', 'run-as', 'com.azurpilot.ghio',
                        'tee', 'no_backup/inference-test.completed'], input=b'passed', capture_output=True, check=True)
    finally:
        adb('forward', '--remove', 'tcp:22302', check=False)


if __name__ == '__main__':
    main()
