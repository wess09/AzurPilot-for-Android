"""构建时接入标准推理客户端，运行时只启动 AP 自身。

Integrates a standard inference client at build time; runtime launches AP itself only.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[1]


def replace_once(text, before, after):
    """接口发生变化时失败，防止发布未接通的新版本。 / Fails on changed integration points before publication."""
    if text.count(before) != 1:
        raise ValueError(f'Unsupported upstream integration point: {before[:60]}')
    return text.replace(before, after, 1)


def transform(name, text):
    """只改显式接口，不安装启动注入或 Linux 宿主服务。 / Changes explicit interfaces without startup hooks or Linux host services."""
    if name == 'rapidocr/utils/typings.py':
        return replace_once(text, 'class EngineType(Enum):', 'class EngineType(Enum):\n    KSERVE = "kserve"')
    if name == 'rapidocr/inference_engine/base.py':
        anchor = 'def get_engine(engine_type: EngineType):'
        # 函数的类型注解会随 RapidOCR 小版本改变，签名须先确认。
        if anchor not in text:
            anchor = next(line for line in text.splitlines() if line.startswith('def get_engine('))
        return replace_once(text, anchor, anchor + '\n    if engine_type == EngineType.KSERVE:\n        from module.ocr.inference_client import KServeInferSession\n        return KServeInferSession\n')
    if name == 'rapidocr/config.yaml':
        return replace_once(text, '    mnn: {}', '    mnn: {}\n    kserve: {}')
    if name == 'rapidocr/main.py':
        return replace_once(text, 'self.text_cls = TextClassifier(cfg.Cls)', 'self.text_cls = TextClassifier(cfg.Cls) if self.use_cls else None')
    if name == 'module/ocr/al_ocr.py':
        # Production OCR must not synchronously save and prune debug images per recognition.
        text, defaults = re.subn(
            r'(\bdef __init__\([^\n]*\bsave_debug_images=)(True|False)', r'\g<1>False', text
        )
        if defaults != 1:
            raise ValueError('AP OCR debug-image default contract changed')
        text = replace_once(text, 'import os\n', 'import os\nfrom module.ocr.inference_client import host_params\n')
        text = text.replace('backend = settings.backend', 'backend = "onnx"')
        for kind in ('RecOnlyOCR', 'RapidOCR', 'DetOnlyOCR'):
            text = text.replace(f'{kind}(params=params)', f'{kind}(params=host_params(params))')
        if 'host_params(params)' not in text:
            raise ValueError('AP OCR creation contract changed')
        return text
    return text


def prepare(ap, site, manifest):
    """将构建材料写进 AP 包和已锁定的依赖。 / Writes build inputs into AP and its locked dependency."""
    # Keep schema defaults and the new-instance template consistent.
    for name in ('module/config/argument/args.json', 'config/template.json'):
        target = ap / name
        data = json.loads(target.read_text(encoding='utf-8'))
        groups = [section['Optimization'] for section in data.values()
                  if isinstance(section, dict) and isinstance(section.get('Optimization'), dict)
                  and 'ScreenshotInterval' in section['Optimization']]
        if len(groups) != 1:
            raise ValueError(f'AP screenshot interval defaults contract changed: {name}')
        for key, value in (('ScreenshotInterval', 0.01), ('CombatScreenshotInterval', 0.3)):
            if name.endswith('args.json'):
                groups[0][key]['value'] = value
            else:
                groups[0][key] = value
        target.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    for name in ('utils/typings.py', 'inference_engine/base.py', 'config.yaml', 'main.py'):
        target = site / 'rapidocr' / name
        target.write_text(transform('rapidocr/' + name, target.read_text(encoding='utf-8')), encoding='utf-8')
    target = ap / 'module/ocr/al_ocr.py'
    target.write_text(transform('module/ocr/al_ocr.py', target.read_text(encoding='utf-8')), encoding='utf-8')
    shutil.copyfile(ROOT / 'runtime/client/kserve.py', ap / 'module/ocr/inference_client.py')
    models = {spec['asset'].removeprefix('models/'): {'sha256': spec['sha256']} for spec in manifest['models']}
    catalogue = ap / 'bin/ocr_models/host-models.json'
    catalogue.write_text(json.dumps({'protocol': 'kserve-v2', 'models': models}, indent=2), encoding='utf-8')
    contract = {'format': 1, 'inference': 'kserve-v2', 'dependency_sha256': hashlib.sha256((ap / 'uv.lock').read_bytes()).hexdigest(),
                'models_sha256': hashlib.sha256(catalogue.read_bytes()).hexdigest()}
    (ap / '.runtime-contract.json').write_text(json.dumps(contract, sort_keys=True), encoding='utf-8')


def main():
    """仅供镜像构建，不会被 App 或 Python 自动加载。 / Build entry point, never automatically loaded by the app or Python."""
    parser = argparse.ArgumentParser()
    parser.add_argument('--ap', required=True, type=Path)
    parser.add_argument('--site', required=True, type=Path)
    args = parser.parse_args()
    manifest = json.loads((ROOT / 'src/coreml/assets/ocr/manifest.json').read_text(encoding='utf-8'))
    prepare(args.ap.resolve(), args.site.resolve(), manifest)


if __name__ == '__main__':
    main()
