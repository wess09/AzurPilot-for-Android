#!/usr/bin/env python3
"""把 APK 侧的六个 MNN OCR 转换模型暂存进 rootfs 归档根部的 ocr-models/。

APK 不再内置权重后，OCR 模型与 Runtime 合并分发：本脚本按 manifest.json 的
mnn.asset 相对路径把 MNN 权重复制到归档根部 ocr-models/（与 opt/ 平级，避免热更
git reset --hard 触碰），并附带 manifest.json 溯源副本。宿主在安装事务内把模型
复制进宿主模型库，复制时按 manifest.json 的 sha256 逐一校验。

Stages the APK-side MNN OCR conversions into the archive-root ocr-models/.

With weights no longer bundled in the APK, OCR models ship merged with the runtime:
this script copies each mnn.asset listed in manifest.json to archive-root
ocr-models/ (sibling of opt/, out of reach of hot-update git resets) plus a
manifest.json copy for provenance; the host copies the models into its own store
inside the install transaction, verifying every file against manifest.json sha256.
"""

import argparse
import hashlib
import json
from pathlib import Path


def stage(rootfs: Path, ocr_assets: Path) -> dict:
    """按清单复制 MNN 权重并返回暂存报告。 / Copies manifest-listed weights and returns a staging report."""
    rootfs = Path(rootfs)
    ocr_assets = Path(ocr_assets)
    manifest = json.loads((ocr_assets / 'manifest.json').read_text(encoding='utf-8'))
    if manifest.get('version') != 2 or len(manifest.get('models', [])) != 6:
        raise ValueError('Merged runtime requires the complete APK model format 2')

    target = rootfs / 'ocr-models'
    staged = []
    for model in manifest['models']:
        asset = model['mnn']['asset']
        relative = Path(asset)
        if relative.is_absolute() or '..' in relative.parts:
            raise ValueError(f'Model asset escapes the manifest layout: {asset}')
        source = ocr_assets / relative
        digest = hashlib.sha256(source.read_bytes()).hexdigest()
        if digest != model['mnn']['sha256']:
            raise ValueError(f'MNN conversion checksum mismatch: {asset}')
        destination = target / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(source.read_bytes())
        staged.append({'asset': asset, 'size': destination.stat().st_size,
                       'sha256': digest})

    (target / 'manifest.json').write_bytes((ocr_assets / 'manifest.json').read_bytes())
    return {'model_format': 2, 'inference': 'kserve-v2', 'staged': staged,
            'total_bytes': sum(item['size'] for item in staged)}


def main() -> None:
    """暂存构建镜像的 OCR 模型并写出报告。 / Stages OCR models into a build root and writes a report."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('rootfs', type=Path)
    parser.add_argument('ocr_assets', type=Path)
    args = parser.parse_args()
    report = stage(args.rootfs, args.ocr_assets)
    (args.rootfs / 'ocr-models/STAGE_REPORT.json').write_text(
        json.dumps(report, indent=2) + '\n', encoding='utf-8')
    print(f"OCR_MODELS_STAGED bytes={report['total_bytes']} files={len(report['staged'])}")


if __name__ == '__main__':
    main()
