#!/usr/bin/env python3
"""让 Android App 成为 WebUI 进程树的生命周期属主，并强制纯回环绑定。

由宿主进程经 PRoot 拉起，切到安装根目录（AZURPILOT_ROOT，默认 /opt/azurpilot）后先执行
热更自愈恢复，再以 venv Python 启动上游 gui.py（仅允许监听 127.0.0.1 / localhost / ::1，
禁止任何 0.0.0.0 局域网暴露）。stdin 管道 EOF 或信号到达时关闭整棵子进程组。

Makes the Android app the lifecycle owner of the WebUI process tree while enforcing loopback-only
binding (`127.0.0.1` / `localhost` / `::1`, rejecting `0.0.0.0`).
"""

import json
import os
import signal
import stat
import subprocess
import sys
import threading

LOOPBACK_HOSTS = ('127.0.0.1', 'localhost', '::1')


def resolve_root() -> str:
    """解析 AP 安装根目录：优先 AZURPILOT_ROOT，其次含 gui.py 的同级目录。

    Resolves the AP install root: AZURPILOT_ROOT first, falling back to adjacent gui.py dir.
    """
    configured = os.environ.get('AZURPILOT_ROOT')
    if configured:
        return configured
    here = os.path.dirname(os.path.abspath(__file__))
    if os.path.isfile(os.path.join(here, 'gui.py')):
        return here
    parent = os.path.dirname(here)
    if os.path.isfile(os.path.join(parent, 'gui.py')):
        return parent
    return here


def read_webui_config(root):
    """读取 Webui 段并保留 YAML 标量类型。 / Reads the Webui section retaining YAML scalar types."""
    import yaml

    with open(os.path.join(root, 'config/deploy.yaml'), encoding='utf-8') as stream:
        return (yaml.safe_load(stream) or {}).get('Deploy', {}).get('Webui', {})


def read_password(root):
    """读取部署口令。 / Reads the deployment password as a string if configured."""
    password = read_webui_config(root).get('Password')
    return str(password) if password is not None else None


def connection_config(root):
    """读取部署配置对应的本机回环连接地址，拒绝 0.0.0.0 等非回环暴露。

    Reads the local loopback endpoint from deploy.yaml, rejecting non-loopback hosts like 0.0.0.0.
    """
    webui = read_webui_config(root)
    host = webui.get('WebuiHost') or '127.0.0.1'
    if host not in LOOPBACK_HOSTS:
        raise ValueError(f'Android WebUI must bind loopback only, got: {host}')
    port = int(webui.get('WebuiPort') if webui.get('WebuiPort') is not None else 25548)
    if not 1 <= port <= 65535:
        raise ValueError('WebUI port must be between 1 and 65535')
    return {
        'host': '[::1]' if ':' in host else host,
        'port': port,
        'tls': bool(webui.get('WebuiSSLKey') and webui.get('WebuiSSLCert')),
    }


def ensure_reload(root):
    """确保本地热更模式开启 EnableReload。 / Ensures EnableReload: true for local updates."""
    import re

    path = os.path.join(root, 'config/deploy.yaml')
    if not os.path.isfile(path):
        return
    with open(path, encoding='utf-8') as stream:
        text = stream.read()
    updated = re.sub(
        r'(?m)^([ \t]*EnableReload:[ \t]*)false([ \t]*(?:#.*)?)$',
        r'\g<1>true\g<2>',
        text,
        count=1,
    )
    if updated != text:
        with open(path + '.tmp', 'w', encoding='utf-8') as stream:
            stream.write(updated)
        os.replace(path + '.tmp', path)


def main():
    """拉起 WebUI 子进程并守望其生命周期。 / Spawns and supervises the WebUI child process tree."""
    root = resolve_root()
    if sys.argv[1:] == ['--describe-connection']:
        print('ANDROID_CONNECTION=' + json.dumps(connection_config(root)))
        return 0
    connection_config(root)
    os.chdir(root)
    ensure_reload(root)
    child = subprocess.Popen(
        [os.path.join(root, '.venv/bin/python'), 'gui.py'],
        cwd=root,
        stdin=subprocess.DEVNULL,
        start_new_session=True,
    )
    closing = threading.Event()

    def stop(*_):
        if closing.is_set():
            return
        closing.set()
        try:
            os.killpg(child.pid, signal.SIGTERM)
        except ProcessLookupError:
            return
        try:
            child.wait(timeout=5)
        except subprocess.TimeoutExpired:
            os.killpg(child.pid, signal.SIGKILL)
            child.wait()

    def watch_stdin():
        try:
            while os.read(sys.stdin.fileno(), 4096):
                pass
        finally:
            stop()

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    try:
        if stat.S_ISFIFO(os.fstat(sys.stdin.fileno()).st_mode):
            threading.Thread(target=watch_stdin, name='android-parent-watch', daemon=True).start()
    except (OSError, ValueError):
        pass
    code = child.wait()
    stop()
    return code


if __name__ == '__main__':
    sys.exit(main())
