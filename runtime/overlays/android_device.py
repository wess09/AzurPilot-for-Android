"""将 Android 前台应用检测限定在当前虚拟屏，不受主屏焦点影响。

Scopes Android foreground app detection to the active virtual display regardless of primary focus.
"""

import importlib.abc
import importlib.machinery
import re
import sys
import time

TARGET_MODULE = 'module.device.method.azurpilot_android'
DISPLAY_HEADER = re.compile(r'(?m)^[ \t]*Display(?:[ \t]+|:)[^\r\n]*')
HEADER_ID = re.compile(r'\b(?:mDisplayId|displayId)[ \t]*=[ \t]*(\d+)\b')
NUMBERED_HEADER = re.compile(r'^Display[ \t]+#?(\d+)\b')
COMPONENT = re.compile(r'(?<![\w.])([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)/[.\w$]+')


def display_section(output, display_id):
    """返回精确匹配 ID 的显示器段，避免解析串屏。 / Returns section for exact display ID."""
    headers = list(DISPLAY_HEADER.finditer(output))
    for index, header in enumerate(headers):
        title = header.group().strip()
        match = HEADER_ID.search(title) or NUMBERED_HEADER.search(title)
        if match and int(match.group(1)) == display_id:
            end = headers[index + 1].start() if index + 1 < len(headers) else len(output)
            return output[header.end():end]
    return ''


def focused_package(output, display_id, activity=False):
    """只从目标屏的焦点或已恢复 Activity 中提取包名。 / Extracts foreground package for target display."""
    section = display_section(output, display_id)
    fields = (
        ('mResumedActivity', 'Resumed', 'topResumedActivity')
        if activity
        else ('mCurrentFocus', 'mFocusedWindow', 'mFocusedApp')
    )
    for field in fields:
        line = re.search(r'(?m)^[ \t]*' + field + r'[ \t]*[:=][ \t]*([^\r\n]+)', section)
        if line:
            match = COMPONENT.search(line.group(1))
            if match:
                return match.group(1)
    return ''


def patch_ap_module(module):
    """幂等替换 Android 前台检测。 / Idempotently replaces app_current for virtual displays."""
    backend = module.AzurPilotAndroid
    if getattr(backend, '_android_display_adapter', False):
        return

    def app_current(self, timeout=30):
        deadline = time.monotonic() + timeout
        display_id = self.azurpilot_android_display_id
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            return ''
        output = self.azurpilot_android_shell_output('dumpsys window displays', timeout=remaining)
        package = focused_package(output, display_id)
        remaining = deadline - time.monotonic()
        if not package and remaining > 0:
            output = self.azurpilot_android_shell_output('dumpsys activity activities', timeout=remaining)
            package = focused_package(output, display_id, activity=True)
        module.logger.attr('App current (azurpilot_android)', package)
        return package

    backend.app_current_azurpilot_android = app_current
    backend._android_display_adapter = True


class _Loader(importlib.abc.Loader):
    def __init__(self, original):
        self.original = original

    def create_module(self, spec):
        return self.original.create_module(spec)

    def exec_module(self, module):
        self.original.exec_module(module)
        patch_ap_module(module)


class _Finder(importlib.abc.MetaPathFinder):
    _android_display_adapter = True

    def find_spec(self, fullname, path, target=None):
        if fullname != TARGET_MODULE:
            return None
        spec = importlib.machinery.PathFinder.find_spec(fullname, path)
        if spec and spec.loader:
            spec.loader = _Loader(spec.loader)
        return spec


def install():
    """延迟安装虚拟屏前台检测适配器。 / Installs virtual-display foreground detector lazily."""
    module = sys.modules.get(TARGET_MODULE)
    if module is not None:
        patch_ap_module(module)
    if not any(getattr(finder, '_android_display_adapter', False) for finder in sys.meta_path):
        sys.meta_path.insert(0, _Finder())
