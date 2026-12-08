#!/usr/bin/env python3
"""对 AzurPilot 使用的 ONNX OCR 模型做真实 CPU 推理，充当 rootfs 的构建质量门。

Opens each pinned ONNX OCR model inside the staged rootfs and runs a finite-output check
before runtime/prepare.py rewires OCR to KServe and strips raw model weights.
"""

from pathlib import Path

import numpy as np
import onnxruntime as ort

ROOT = Path(__file__).resolve().parent
MODELS = (
    'bin/ocr_models/ppocr-v6/PP-OCRv6_tiny_rec.onnx',
    'bin/ocr_models/ppocr-v6/PP-OCRv6_small_rec.onnx',
    'bin/ocr_models/ppocr-v6/PP-OCRv6_medium_rec.onnx',
    'bin/ocr_models/azur_lane/alocr-en-us-v2.6.nvc.onnx',
    'bin/ocr_models/zh-CN/alocr-zh-cn-v3.dtk.onnx',
    'bin/ocr_models/det/PP-OCRv6_tiny_det.onnx',
)


def main():
    """逐一推理 MODELS 中的模型，校验输出非空且全部元素有限。

    Runs each pinned ONNX model on CPU and verifies outputs are non-empty and finite.
    """
    for relative in MODELS:
        model = ROOT / relative
        if not model.is_file():
            raise FileNotFoundError(model)
        options = ort.SessionOptions()
        options.log_severity_level = 3
        options.intra_op_num_threads = 2
        session = ort.InferenceSession(
            str(model),
            sess_options=options,
            providers=['CPUExecutionProvider'],
        )
        source = session.get_inputs()[0]
        baseline = (1, 3, 64, 64) if '_det.onnx' in relative else (1, 3, 48, 320)
        shape = tuple(d if isinstance(d, int) else baseline[index] for index, d in enumerate(source.shape))
        inputs = np.zeros(shape, dtype=np.float32)
        output = session.run(None, {source.name: inputs})
        if not output or not all(np.isfinite(value).all() and value.size for value in output):
            raise RuntimeError(f'OCR model inference invalid: {relative}')
        print(f'OCR_OK {relative}: {[value.shape for value in output]}')


if __name__ == '__main__':
    main()
