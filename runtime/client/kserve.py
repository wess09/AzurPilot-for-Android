"""AP 的标准推理客户端，前后处理仍由 RapidOCR 负责。

Standard AP inference client. RapidOCR retains preprocessing and postprocessing.
"""
import json
import os
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.parse import urlsplit

import numpy as np
from rapidocr.inference_engine.base import InferSession


class KServeInferSession(InferSession):
    """仅发送 FP32 张量，不加载任何本地推理引擎。 / Sends FP32 tensors without local inference engines."""

    def __init__(self, config):
        root = Path(config.model_root_dir).resolve() / 'bin/ocr_models'
        model = Path(config.model_path).resolve().relative_to(root).as_posix()
        catalogue = json.loads((root / 'host-models.json').read_text(encoding='utf-8'))
        spec = catalogue['models'][model]
        self.model = spec['sha256']
        self.address = os.environ['AZURPILOT_INFERENCE_URL'].rstrip('/')
        url = urlsplit(self.address)
        if url.scheme != 'http' or url.hostname != '127.0.0.1' or url.username or url.query or url.fragment:
            raise ValueError('Inference endpoint must be the local host service')
        self._token = os.environ['AZURPILOT_INFERENCE_TOKEN']
        self._endpoint = f'{self.address}/v2/models/{self.model}'
        metadata, _ = self._request(self._endpoint)
        if metadata['name'] != self.model or len(metadata['inputs']) != 1 or len(metadata['outputs']) != 1:
            raise ValueError('Invalid model metadata')
        self._input = metadata['inputs'][0]['name']
        self._output = metadata['outputs'][0]['name']

    def _request(self, url, body=None, header_size=None):
        headers = {'X-AzurPilot-Token': self._token}
        if body is not None:
            headers['Content-Type'] = 'application/octet-stream'
            headers['Inference-Header-Content-Length'] = str(header_size)
        request = Request(url, data=body, headers=headers)
        with urlopen(request, timeout=90) as response:
            payload = response.read(64 * 1024 * 1024 + 1)
            if len(payload) > 64 * 1024 * 1024:
                raise ValueError('Inference response is too large')
            size = int(response.headers.get('Inference-Header-Content-Length', len(payload)))
            if not 0 < size <= len(payload):
                raise ValueError('Invalid inference header size')
            return json.loads(payload[:size]), payload[size:]

    def __call__(self, input_content):
        tensor = np.asarray(input_content, dtype='<f4', order='C')
        if tensor.ndim != 4 or tensor.size > 16 * 1024 * 1024 or not np.isfinite(tensor).all():
            raise ValueError('Expected a finite NCHW FP32 tensor')
        header = json.dumps({
            'parameters': {'binary_data_output': True},
            'inputs': [{'name': self._input, 'datatype': 'FP32', 'shape': list(tensor.shape),
                        'parameters': {'binary_data_size': tensor.nbytes}}],
        }, separators=(',', ':')).encode()
        result, data = self._request(self._endpoint + '/infer', header + tensor.tobytes(), len(header))
        if result.get('model_name') != self.model or len(result['outputs']) != 1:
            raise ValueError('Inference response model mismatch')
        output = result['outputs'][0]
        shape = output['shape']
        if output['name'] != self._output or output['datatype'] != 'FP32' or not shape or any(not isinstance(n, int) or n <= 0 for n in shape):
            raise ValueError('Invalid inference output contract')
        count = int(np.prod(shape, dtype=np.int64))
        if not 0 < count <= 16 * 1024 * 1024:
            raise ValueError('Invalid inference output shape')
        if data:
            if len(data) != count * 4 or output['parameters']['binary_data_size'] != len(data):
                raise ValueError('Truncated inference output')
            values = np.frombuffer(data, dtype='<f4').reshape(shape)
        else:
            values = np.asarray(output['data'], dtype=np.float32).reshape(shape)
        if not np.isfinite(values).all():
            raise ValueError('Non-finite inference output')
        return values

    def have_key(self, key='character'):
        """字典来自 AP 的原始文件。 / Dictionaries remain original AP files."""
        return False

    def get_character_list(self, key='character'):
        """禁止把字典职责迁入宿主。 / Dictionaries do not belong to the host."""
        raise KeyError(key)


def host_params(params):
    """显式选择协议引擎，不修改全局 ONNX 工厂。 / Explicitly selects a protocol engine without global ONNX hooks."""
    from rapidocr import EngineType
    return {**params, 'Det.engine_type': EngineType.KSERVE, 'Rec.engine_type': EngineType.KSERVE}
