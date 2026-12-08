"""在 AP 启动游戏前关闭兼容缩放、通知特权桥登记最近启动包并在启动后请求虚拟屏焦点。

Best-effort disables compatibility scaling before launch, routes through Bridge `app_start`
when available (so SdkTaskRepatriator tracks the package), and requests window focus afterward.
"""

import importlib.abc
import sys
import time

TARGET_MODULE = 'module.device.method.azurpilot_android'


def patch_ap_module(module):
    """接入应用准备、特权桥启动通知与窗口聚焦。 / Installs app_prepare, app_start, and app_focus."""
    backend = module.AzurPilotAndroid
    if getattr(backend, '_android_launch_adapter', False):
        return
    original = backend.app_start_azurpilot_android

    def wait_for_primary_login(self, wait):
        if not wait:
            return
        for _ in range(12):
            time.sleep(1)
            if not self._azurpilot_android_call({'method': 'ping'}).get('loginOnPrimary'):
                return
        from module.exception import RequestHumanTakeover
        raise RequestHumanTakeover('请在手机主屏完成游戏授权，再继续任务')

    def app_start(self, package=None, activity=None, wait=True):
        target = package or self.package
        ping = self._azurpilot_android_call({'method': 'ping'})
        capabilities = ping.get('capabilities', {})
        display_id = ping.get('displayId')
        if ping.get('loginOnPrimary'):
            wait_for_primary_login(self, wait)
            return None
        if capabilities.get('nativeGameResolution') and display_id is not None:
            try:
                response = self._azurpilot_android_call({
                    'method': 'app_prepare',
                    'package': target,
                    'displayId': display_id,
                })
                if not response.get('ok'):
                    module.logger.warning(
                        f'Android 原生分辨率准备失败，已跳过: {response.get("error", "unknown")}'
                    )
            except Exception as error:
                module.logger.warning(f'Android 原生分辨率准备暂不可用，已跳过: {error}')

        started_via_bridge = False
        login_on_primary = False
        if capabilities.get('appStart') and display_id is not None:
            try:
                response = self._azurpilot_android_call({
                    'method': 'app_start',
                    'package': target,
                    'activity': activity,
                    'displayId': display_id,
                })
                if response.get('ok'):
                    started_via_bridge = True
                    login_on_primary = response.get('loginOnPrimary', False)
                    if wait and not login_on_primary:
                        time.sleep(1)
                else:
                    module.logger.warning(
                        f'Android 桥启动应用失败，回退默认启动: {response.get("error", "unknown")}'
                    )
            except Exception as error:
                module.logger.warning(f'Android 桥启动应用异常，回退默认启动: {error}')

        if login_on_primary:
            wait_for_primary_login(self, wait)
            return None
        result = None if started_via_bridge else original(self, package=package, activity=activity, wait=wait)

        try:
            ping = self._azurpilot_android_call({'method': 'ping'})
            if not ping.get('capabilities', {}).get('appFocus'):
                module.logger.warning('Android 桥不支持启动聚焦，请更新 APK 并重启应用')
                return result
            response = self._azurpilot_android_call({
                'method': 'app_focus',
                'package': target,
                'displayId': ping['displayId'],
            })
            login_on_primary = response.get('loginOnPrimary', False)
            if not response.get('ok'):
                module.logger.warning(f'Android 启动聚焦失败: {response.get("error", "unknown")}')
        except Exception as error:
            module.logger.warning(f'Android 启动聚焦暂不可用: {error}')
        if login_on_primary:
            wait_for_primary_login(self, wait)
        return result

    backend.app_start_azurpilot_android = app_start
    backend._android_launch_adapter = True


class _Loader(importlib.abc.Loader):
    def __init__(self, original):
        self.original = original

    def create_module(self, spec):
        return self.original.create_module(spec)

    def exec_module(self, module):
        self.original.exec_module(module)
        patch_ap_module(module)


class _Finder(importlib.abc.MetaPathFinder):
    _android_launch_adapter = True

    def find_spec(self, fullname, path, target=None):
        if fullname != TARGET_MODULE:
            return None
        for finder in sys.meta_path[sys.meta_path.index(self) + 1 :]:
            spec = finder.find_spec(fullname, path, target)
            if spec is not None:
                if spec.loader:
                    spec.loader = _Loader(spec.loader)
                return spec
        return None


def install():
    """延迟安装启动适配器。 / Installs launch adapter lazily and idempotently."""
    module = sys.modules.get(TARGET_MODULE)
    if module is not None:
        patch_ap_module(module)
    if not any(getattr(finder, '_android_launch_adapter', False) for finder in sys.meta_path):
        sys.meta_path.insert(0, _Finder())
