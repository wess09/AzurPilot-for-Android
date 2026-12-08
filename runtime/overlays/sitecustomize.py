"""仅在 AzurPilot for Android 运行时启用进程、设备、装备码、更新与时间兼容层。

本文件被放入 venv 的 site-packages 或 PYTHONPATH 根目录，由 site 机制自动加载；
必须通过 AZURPILOT_ANDROID=1 门控，防止影响非宿主或构建机解释器。OCR 已在构建期由
runtime/prepare.py 切至 KServe HTTP 推理，不再加载旧式本地 Tensor 代理。

Enables process, device, equipment-code, NTP, config, and update compatibility layers inside
the AzurPilot for Android runtime. Gated on AZURPILOT_ANDROID=1. OCR is wired at build time via
runtime/prepare.py (KServe HTTP), so legacy local tensor proxies are not loaded here.
"""

import os
import sys

if os.environ.get("AZURPILOT_ANDROID") == "1":
    from android_process_compat import install as install_process_compat

    install_process_compat()

    from android_equipment import install as install_equipment

    install_equipment()

    from android_device import install as install_device

    install_device()

    from android_app_launch import install as install_app_launch

    install_app_launch()

    from android_capture import install as install_capture

    install_capture()

    try:
        from android_ntp import install as install_ntp

        install_ntp()
    except ImportError as error:
        print(f'[azurpilot] android_ntp overlay unavailable, skipped: {error}', file=sys.stderr)

    from android_update import install as install_update

    install_update()

    try:
        from android_config_compat import install as install_config_compat

        install_config_compat()
    except ImportError as error:
        print(f'[azurpilot] android_config_compat overlay unavailable, skipped: {error}', file=sys.stderr)
