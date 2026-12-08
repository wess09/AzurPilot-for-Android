"""在 Android PRoot 环境下为 psutil 的子进程枚举提供 /proc 后备实现。

Provides a /proc fallback for psutil.Process.children under Android PRoot.
"""

from pathlib import Path

import psutil


def _read_stat(path: Path) -> tuple[str, int, int]:
    """解析 /proc/<pid>/stat，返回 (状态, ppid, 启动时刻)。

    Parses /proc/<pid>/stat into (state, ppid, start ticks).
    """
    raw = path.read_text(encoding="ascii")
    closing = raw.rfind(")")
    if closing < 0:
        raise ValueError("invalid /proc stat")
    fields = raw[closing + 1 :].split()
    if len(fields) <= 19:
        raise ValueError("short /proc stat")
    return fields[0], int(fields[1]), int(fields[19])


def proc_children(pid: int, recursive: bool = False, proc_root: Path = Path("/proc")) -> list[int]:
    """枚举指定进程的后代，仅限同 UID 且创建时间不早于父进程的条目。

    Enumerates descendants of a process under the same UID without PID-reuse false positives.
    """
    root = proc_root / str(pid)
    owner = root.stat().st_uid
    _, _, root_ticks = _read_stat(root / "stat")
    children_by_parent: dict[int, list[tuple[int, int]]] = {}
    for entry in proc_root.iterdir():
        if not entry.name.isdigit() or entry.name == str(pid):
            continue
        try:
            if entry.stat().st_uid != owner:
                continue
            state, ppid, ticks = _read_stat(entry / "stat")
        except (OSError, ValueError):
            continue
        if state == "Z":
            continue
        children_by_parent.setdefault(ppid, []).append((int(entry.name), ticks))

    result: list[int] = []
    seen = {pid}
    pending = [(pid, root_ticks)]
    while pending:
        parent_pid, parent_ticks = pending.pop()
        for child_pid, child_ticks in children_by_parent.get(parent_pid, []):
            if child_pid in seen or child_ticks < parent_ticks:
                continue
            seen.add(child_pid)
            result.append(child_pid)
            if recursive:
                pending.append((child_pid, child_ticks))
    return result


def install() -> None:
    """给 psutil.Process.children 装上 Android /proc 兼容后备。

    Patches psutil.Process.children with the Android /proc fallback on AccessDenied.
    """
    original = psutil.Process.children

    def children(self, recursive=False):
        try:
            return original(self, recursive=recursive)
        except (psutil.AccessDenied, PermissionError):
            try:
                return [psutil.Process(pid) for pid in proc_children(self.pid, recursive)]
            except (OSError, ValueError) as exc:
                raise psutil.AccessDenied(self.pid, msg=f"Android /proc children unavailable: {exc}") from exc

    psutil.Process.children = children
