#!/usr/bin/env python3

import sys
from pathlib import Path
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from merge_config import merge_config  # noqa: E402


class MergeConfigTests(unittest.TestCase):
    def test_empty_config(self):
        result = merge_config("")
        parsed = tomllib.loads(result)
        self.assertEqual(parsed["model"], "gpt-6.2-astra")
        self.assertEqual(parsed["model_provider"], "agentrouter")

    def test_preserves_unrelated_settings(self):
        original = """# Existing configuration
model = \"gpt-5.6-sol\"
approval_policy = \"on-request\"

[features]
web_search = true

[model_providers.other]
name = \"Other\"
base_url = \"https://example.com/v1\"
wire_api = \"responses\"
"""
        parsed = tomllib.loads(merge_config(original))
        self.assertEqual(parsed["approval_policy"], "on-request")
        self.assertTrue(parsed["features"]["web_search"])
        self.assertEqual(parsed["model_providers"]["other"]["name"], "Other")
        self.assertEqual(parsed["model"], "gpt-6.2-astra")

    def test_replaces_existing_agentrouter_section(self):
        original = """model = \"old-model\"
model_provider = \"agentrouter\"

[model_providers.agentrouter]
name = \"Old AgentRouter\"
base_url = \"https://old.invalid/v1\"
wire_api = \"responses\"

[model_providers.agentrouter.auth]
command = \"old-command\"

[shell_environment_policy]
inherit = \"core\"
"""
        result = merge_config(original)
        parsed = tomllib.loads(result)
        provider = parsed["model_providers"]["agentrouter"]
        self.assertEqual(provider["name"], "AgentRouter")
        self.assertEqual(provider["base_url"], "https://agentrouter.org/v1")
        self.assertEqual(
            parsed["shell_environment_policy"]["inherit"],
            "core",
        )
        self.assertEqual(result.count("[model_providers.agentrouter]"), 1)

    def test_model_is_listed_under_provider(self):
        parsed = tomllib.loads(merge_config(""))
        models = parsed["model_providers"]["agentrouter"]["models"]
        self.assertEqual(models["gpt-6.2-astra"]["name"], "GPT-6.2 Astra")
        self.assertEqual(parsed["model_providers"]["agentrouter"]["auth"]["command"], "/usr/bin/security")

    def test_windows_dpapi_auth(self):
        key_file = r"C:\Users\O'Brien\.codex\agentrouter-key.dpapi"
        parsed = tomllib.loads(merge_config("", auth="dpapi", key_file=key_file))
        auth = parsed["model_providers"]["agentrouter"]["auth"]
        self.assertEqual(auth["command"], "powershell.exe")
        self.assertEqual(auth["args"][:3], ["-NoProfile", "-NonInteractive", "-Command"])
        # the path survives TOML escaping, with the apostrophe doubled for PowerShell
        self.assertIn(r"C:\Users\O''Brien\.codex\agentrouter-key.dpapi", auth["args"][3])
        self.assertIn("ConvertTo-SecureString", auth["args"][3])

    def test_dpapi_needs_key_file(self):
        with self.assertRaises(SystemExit):
            merge_config("", auth="dpapi")

    def test_rejects_invalid_existing_toml(self):
        with self.assertRaises(SystemExit):
            merge_config("model = [")


if __name__ == "__main__":
    unittest.main()
