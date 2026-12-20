#!/usr/bin/env python3
"""Verify that the Android Runtime source contains the complete MCP mount."""
from __future__ import annotations

import argparse
from pathlib import Path


REQUIRED = (
    "module/api/app.py",
    "module/config/mcp_helper.py",
    "module/runtime/mcp_auth.py",
    "module/mcp/__init__.py",
    "module/mcp/device_contract.py",
    "module/mcp/device_worker.py",
    "module/mcp/execution.py",
    "module/mcp/lifecycle.py",
    "module/mcp/registry.py",
    "module/mcp/server_sse.py",
    "module/mcp/statistics.py",
    "module/mcp/tools.py",
)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, required=True)
    args = parser.parse_args()
    root = args.source.resolve()
    missing = [name for name in REQUIRED if not (root / name).is_file()]
    if missing:
        raise SystemExit("missing Android Runtime MCP files:\n" + "\n".join(missing))

    app = (root / "module/api/app.py").read_text(encoding="utf-8")
    server = (root / "module/mcp/server_sse.py").read_text(encoding="utf-8")
    checks = {
        "create_app exposes mount_mcp": "mount_mcp=True" in app,
        "WebUI imports MCP factory": "from module.mcp.server_sse import create_app" in app,
        "WebUI mounts /mcp": "Mount('/mcp', mcp_app)" in app,
        "MCP server defines SSE route": 'path.endswith("/sse")' in server,
        "MCP server defines messages route": 'path.endswith("/messages")' in server,
    }
    failed = [name for name, ok in checks.items() if not ok]
    if failed:
        raise SystemExit("Android Runtime MCP route checks failed:\n" + "\n".join(failed))
    print(f"MCP_RUNTIME_OK source={root}")
    print("required_files=" + str(len(REQUIRED)))
    for name in checks:
        print("PASS " + name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
