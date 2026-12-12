#!/usr/bin/env python3
"""清理 rootfs 内的原始 OCR 权重文件，校验清单一致性并写出 MNN KServe 运行时契约。

在原始模型质量门与 runtime/prepare.py 之后执行：校验全部六个模型与 src/coreml/assets/ocr/manifest.json
的 SHA-256 一致，移除冗余 ONNX/ncnn/cnocr/rapidocr 权重并生成 .runtime-contract.json。

Prunes source OCR weights inside the staged rootfs and writes the KServe runtime contract.

Runs after the source-model gate and runtime/prepare.py: verifies all six models match
src/coreml/assets/ocr/manifest.json by SHA-256, removes raw weight files under known OCR folders,
and writes .runtime-contract.json for RuntimeInstaller verification.
"""

import argparse
import hashlib
import json
from pathlib import Path

WEIGHT_SUFFIXES = {'.onnx', '.bin', '.param', '.params'}


def compact(root, manifest):
    """验证源模型哈希、清理原始权重并生成 OCR_SIZE_REPORT 与 .runtime-contract.json。

    Validates source model hashes, prunes raw weights, and writes OCR_SIZE_REPORT and
    the kserve-v2 runtime contract.
    """
    root = Path(root).resolve(strict=True)
    install = root / 'opt/azurpilot'
    if manifest.get('version') != 2 or len(manifest.get('models', [])) != 6:
        raise ValueError('Weight-free runtime requires the complete APK model format 2')

    for model in manifest['models']:
        relative = Path(model['asset']).relative_to('models')
        target = install / 'bin/ocr_models' / relative
        if not target.resolve().is_relative_to(root) or target.is_symlink():
            raise ValueError('OCR source escapes the build root')
        if not target.is_file():
            raise FileNotFoundError(target)
        if hashlib.sha256(target.read_bytes()).hexdigest() != model['sha256']:
            raise ValueError(f'AP model changed; regenerate APK conversion: {relative}')

    folders = [install / 'bin/ocr_models', install / 'bin/cnocr_models']
    for venv in [install / '.venv', root / 'opt/azurpilot-venv']:
        for site in venv.glob('lib/python*/site-packages'):
            # ONNX Runtime ships sample models that the Android runtime never uses.
            folders.extend([site / 'rapidocr/models', site / 'onnxruntime/datasets'])

    retired = []
    for folder in folders:
        if not folder.exists():
            continue
        if not folder.resolve().is_relative_to(root):
            raise ValueError('OCR model folder escapes the build root')
        for path in folder.rglob('*'):
            if path.suffix not in WEIGHT_SUFFIXES or not path.is_file():
                continue
            if path.is_symlink() or not path.resolve().is_relative_to(root):
                raise ValueError('OCR weight escapes the build root')
            retired.append({
                'path': path.relative_to(root).as_posix(),
                'size': path.stat().st_size,
                'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
            })

    for item in retired:
        (root / item['path']).unlink()

    catalogue = install / 'bin/ocr_models/host-models.json'
    if catalogue.is_file():
        uv_lock = install / 'uv.lock'
        contract = {
            'format': 1,
            'inference': 'kserve-v2',
            'dependency_sha256': hashlib.sha256(uv_lock.read_bytes()).hexdigest() if uv_lock.is_file() else '',
            'models_sha256': hashlib.sha256(catalogue.read_bytes()).hexdigest(),
        }
        (install / '.runtime-contract.json').write_text(
            json.dumps(contract, indent=2, sort_keys=True) + '\n',
            encoding='utf-8',
        )

    return {
        'model_format': 2,
        'inference': 'kserve-v2',
        'removed_bytes': sum(item['size'] for item in retired),
        'retired': retired,
    }


def main():
    """裁剪构建镜像并写入 OCR 瘦身报告。 / Compacts a build root and writes its report."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('rootfs', type=Path)
    parser.add_argument('manifest', type=Path)
    args = parser.parse_args()
    report = compact(args.rootfs, json.loads(args.manifest.read_text(encoding='utf-8')))
    install = args.rootfs / 'opt/azurpilot'
    (install / 'OCR_SIZE_REPORT.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    (install / 'ocr-host-models.json').write_bytes(args.manifest.read_bytes())
    retired_file = args.manifest.parent / 'retired-models.json'
    if retired_file.is_file():
        (install / 'ocr-retired-models.json').write_bytes(retired_file.read_bytes())
    print(f"OCR_WEIGHTS_REMOVED bytes={report['removed_bytes']} files={len(report['retired'])}")


if __name__ == '__main__':
    main()
