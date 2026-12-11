#!/usr/bin/env python3
"""首次部署时创建 Android 虚拟屏实例配置，不覆盖用户已有配置。

Creates the Android virtual-display instance config on first deployment without overwriting
an existing user config.
"""

import json
import os
from pathlib import Path
from typing import Any

INSTANCE_FILE = 'config/ap.json'
GLOBAL_SECTION_MARKERS = {'Emulator', 'Optimization'}


def global_section(data: dict[str, Any]) -> dict[str, Any]:
    """按结构标记定位配置中的全局段（Emulator / Optimization 所在节）。

    Locates the global section (holding Emulator / Optimization) using structural markers.
    """
    found = [
        key for key, value in data.items()
        if isinstance(value, dict) and GLOBAL_SECTION_MARKERS <= set(value)
    ]
    if len(found) != 1:
        raise SystemExit(f'上游 schema 变动：全局段不唯一 {found}')
    return data[found[0]]


def main() -> None:
    """从模板播种 Android 实例配置；实例已存在时幂等跳过。

    Seeds config/ap.json from config/template.json if missing; idempotent when present.
    """
    root = Path(os.environ.get('AZURPILOT_ROOT', '/opt/azurpilot'))
    source = root / 'config/template.json'
    target = root / INSTANCE_FILE
    if target.exists():
        print('AzurPilot instance already exists')
        return
    data = json.loads(source.read_text(encoding='utf-8'))
    section = global_section(data)
    section['Emulator'].update({
        'Serial': 'azurpilot_android',
        'PackageName': 'com.bilibili.azurlane',
        'ScreenshotMethod': 'azurpilot_android',
        'ControlMethod': 'azurpilot_android',
        'ScreenshotDedithering': False,
    })
    section['Optimization'].update({
        'ScreenshotInterval': 0.01,
        'CombatScreenshotInterval': 0.3,
        'OcrDevice': 'cpu',
        'OcrBackend': 'onnxruntime',
    })
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print('Seeded AzurPilot for Android instance')


if __name__ == '__main__':
    main()
