"""Static contract checks for the Android Runtime MCP mount."""
from pathlib import Path
import os
import unittest


ROOT = Path(os.environ.get("AZURPILOT_SOURCE", Path(__file__).parents[2] / "tools/.cache/azurpilot-api"))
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


class AndroidMcpContractTest(unittest.TestCase):
    def test_complete_mcp_tree_is_present(self):
        missing = [name for name in REQUIRED if not (ROOT / name).is_file()]
        self.assertEqual(missing, [], f"missing MCP files in Android source: {missing}")

    def test_webui_mounts_mcp_and_sse_contract_exists(self):
        app = (ROOT / "module/api/app.py").read_text(encoding="utf-8")
        server = (ROOT / "module/mcp/server_sse.py").read_text(encoding="utf-8")
        self.assertIn("mount_mcp=True", app)
        self.assertIn("from module.mcp.server_sse import create_app", app)
        self.assertIn("Mount('/mcp', mcp_app)", app)
        self.assertRegex(server, r"path\.endswith\([\"']/sse[\"']")
        self.assertRegex(server, r"path\.endswith\([\"']/messages[\"']")


if __name__ == "__main__":
    unittest.main()
