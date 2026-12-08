"""从固定模型身份生成并验证唯一 MNN 权重，不调用带遥测的转换器包装。

Converts and verifies registered models using MNN directly, without the telemetry wrapper.
"""
import argparse
import hashlib
import json
from pathlib import Path
import MNN
import _tools
import numpy as np
import onnxruntime as ort

ROOT = Path(__file__).resolve().parents[2]


def digest(path):
    """计算可复验的模型身份。 / Computes reproducible model identity."""
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def main():
    """每个模型先验证来源，再比较真实 MNN 与 ONNX 输出。 / Verifies source identity and compares actual MNN/ONNX outputs."""
    parser = argparse.ArgumentParser()
    parser.add_argument('--source', type=Path, default=ROOT / 'tools/.cache/azurpilot-api/bin/ocr_models')
    args = parser.parse_args()
    assets = ROOT / 'src/coreml/assets/ocr'
    manifest_path = assets / 'manifest.json'
    manifest = json.loads(manifest_path.read_text(encoding='utf-8'))
    reports = []
    for model in manifest['models']:
        source = args.source / model['asset'].removeprefix('models/')
        assert digest(source) == model['sha256'], f'Model identity changed: {source.name}'
        output = assets / 'mnn' / (source.stem + '.mnn')
        temporary = output.with_suffix('.partial.mnn')
        output.parent.mkdir(parents=True, exist_ok=True)
        _tools.mnnconvert(['mnnconvert', '-f', 'ONNX', '--modelFile', str(source), '--MNNModel', str(temporary), '--bizCode', 'AzurPilot'])
        assert temporary.is_file() and temporary.stat().st_size > 0
        network = MNN.Interpreter(str(temporary))
        session = network.createSession({'backend': 'CPU', 'numThread': 2})
        options = ort.SessionOptions()
        options.intra_op_num_threads = 2
        reference = ort.InferenceSession(str(source), sess_options=options, providers=['CPUExecutionProvider'])
        detected = '/det/' in model['asset']
        shapes = [(1, 3, 320, 320), (1, 3, 128, 128)] if detected else [(1, 3, 48, 320), (1, 3, 48, 64), (2, 3, 48, 320)]
        output_shape = None
        error_max = 0.0
        for index, shape in enumerate(shapes):
            values = np.random.default_rng(41).uniform(-1, 1, shape).astype(np.float32)
            tensor = network.getSessionInput(session)
            network.resizeTensor(tensor, shape)
            network.resizeSession(session)
            tensor.copyFrom(MNN.Tensor(shape, MNN.Halide_Type_Float, values, MNN.Tensor_DimensionType_Caffe))
            assert network.runSession(session) == 0, f'MNN inference failed: {source.name} {shape}'
            result = network.getSessionOutput(session)
            host = MNN.Tensor(result.getShape(), MNN.Halide_Type_Float,
                              np.zeros(result.getShape(), dtype=np.float32), MNN.Tensor_DimensionType_Caffe)
            result.copyToHostTensor(host)
            actual = np.asarray(host.getData(), dtype=np.float32).reshape(host.getShape())
            expected = reference.run(None, {model['inputs'][0]['name']: values})[0]
            assert actual.shape == expected.shape, f'Output shape mismatch: {source.name} {shape}: {actual.shape} != {expected.shape}'
            assert np.isfinite(actual).all()
            error = float(np.max(np.abs(actual - expected)))
            assert error < 0.03, f'MNN output mismatch: {source.name} {shape}, error={error}'
            error_max = max(error_max, error)
            if index == 0:
                output_shape = list(actual.shape)
            reports.append({'model': source.name, 'shape': shape, 'max_abs_error': error})
        temporary.replace(output)
        model['mnn'] = {'asset': 'mnn/' + output.name, 'sha256': digest(output), 'converter': 'MNN==3.6.1',
                        'input_layout': 'nchw', 'input_shape': list(shapes[0]), 'output_shape': output_shape,
                        'validated_dynamic_shapes': [list(shape) for shape in shapes], 'cpu_max_abs_error': error_max}
        model.pop('litert', None)
        manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
        print(f'Validated {source.name}: max_abs_error={error_max}', flush=True)
    (ROOT / 'tools/.cache/mnn-model-validation.json').write_text(json.dumps(reports, indent=2), encoding='utf-8')


if __name__ == '__main__':
    main()
