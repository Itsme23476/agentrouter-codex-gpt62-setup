#!/usr/bin/env python3
"""Print the AgentRouter settings saved in a Codex config.toml. Never reads or prints the API key."""

from pathlib import Path
import sys
import tomllib

path = Path(sys.argv[1])
if not path.is_file():
    raise SystemExit(f"Configuration not found: {path}")
with path.open("rb") as handle:
    config = tomllib.load(handle)

provider = config.get("model_providers", {}).get("agentrouter", {})
auth = provider.get("auth", {})

print(f"Configuration: {path}")
print(f"Model: {config.get('model', '<not set>')}")
print(f"Selected provider: {config.get('model_provider', '<not set>')}")
print(f"Base URL: {provider.get('base_url', '<not set>')}")
print(f"Wire API: {provider.get('wire_api', '<not set>')}")
print(f"Command-backed authentication: {'configured' if auth.get('command') else 'missing'}")
