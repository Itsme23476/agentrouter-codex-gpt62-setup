#!/usr/bin/env python3
"""Safely merge the AgentRouter provider into a user-level Codex config."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile
import time
import tomllib


MODEL_ID = "gpt-6.2-astra"
MODEL_NAME = "GPT-6.2 Astra"

# macOS: the key lives in Keychain and Codex asks for it on demand.
KEYCHAIN_AUTH = """command = \"/usr/bin/security\"
args = [\"find-generic-password\", \"-s\", \"agentrouter-codex\", \"-a\", \"codex\", \"-w\"]
"""

# Windows: the key lives in a file encrypted with DPAPI for the current Windows user only,
# and PowerShell decrypts it on demand. Same idea as Keychain: no plain-text key in config.toml.
DPAPI_SCRIPT = (
    "$s = Get-Content -Raw -LiteralPath '{key_file}' | ConvertTo-SecureString; "
    "[Runtime.InteropServices.Marshal]::PtrToStringBSTR("
    "[Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))"
)


def provider_block(auth: str = "keychain", key_file: str = "") -> str:
    if auth == "dpapi":
        if not key_file:
            raise SystemExit("--key-file is required with --auth dpapi")
        script = DPAPI_SCRIPT.format(key_file=key_file.replace("'", "''"))
        args = ["-NoProfile", "-NonInteractive", "-Command", script]
        # json.dumps output is a valid TOML basic string/array for these characters.
        auth_lines = f'command = "powershell.exe"\nargs = {json.dumps(args)}\n'
    else:
        auth_lines = KEYCHAIN_AUTH
    return (
        "[model_providers.agentrouter]\n"
        'name = "AgentRouter"\n'
        'base_url = "https://agentrouter.org/v1"\n'
        'wire_api = "responses"\n'
        "\n"
        "[model_providers.agentrouter.models]\n"
        f'"{MODEL_ID}" = {{ name = "{MODEL_NAME}" }}\n'
        "\n"
        "[model_providers.agentrouter.auth]\n"
        + auth_lines
    )


ROOT_BLOCK = f'model = "{MODEL_ID}"\nmodel_provider = "agentrouter"\n'
TABLE_RE = re.compile(r"^\s*\[\[?\s*([^\]]+?)\s*\]\]?\s*(?:#.*)?$")
ROOT_KEY_RE = re.compile(r"^\s*(model|model_provider)\s*=")


def parse_toml(text: str, label: str) -> None:
    try:
        tomllib.loads(text)
    except tomllib.TOMLDecodeError as exc:
        raise SystemExit(f"Refusing to modify invalid TOML in {label}: {exc}") from exc


def table_name(line: str) -> str | None:
    match = TABLE_RE.match(line)
    return match.group(1).strip() if match else None


def merge_config(original: str, auth: str = "keychain", key_file: str = "") -> str:
    if original.strip():
        parse_toml(original, "the existing configuration")

    kept: list[str] = []
    current_table: str | None = None
    skipping_agentrouter = False

    for line in original.splitlines():
        header = table_name(line)
        if header is not None:
            current_table = header
            skipping_agentrouter = (
                header == "model_providers.agentrouter"
                or header.startswith("model_providers.agentrouter.")
            )
            if skipping_agentrouter:
                continue

        if skipping_agentrouter:
            continue

        if current_table is None and ROOT_KEY_RE.match(line):
            continue

        kept.append(line)

    while kept and not kept[-1].strip():
        kept.pop()

    first_table = next(
        (index for index, line in enumerate(kept) if table_name(line) is not None),
        len(kept),
    )

    before = kept[:first_table]
    after = kept[first_table:]
    while before and not before[-1].strip():
        before.pop()

    merged_lines = before[:]
    if merged_lines:
        merged_lines.append("")
    merged_lines.extend(ROOT_BLOCK.rstrip().splitlines())
    if after:
        merged_lines.append("")
        merged_lines.extend(after)

    while merged_lines and not merged_lines[-1].strip():
        merged_lines.pop()
    merged_lines.extend(["", *provider_block(auth, key_file).rstrip().splitlines(), ""])

    result = "\n".join(merged_lines)
    parse_toml(result, "the generated configuration")
    return result


def write_atomic(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(
        mode="w",
        encoding="utf-8",
        dir=path.parent,
        prefix=f".{path.name}.",
        delete=False,
    ) as handle:
        handle.write(text)
        temporary = Path(handle.name)
    os.chmod(temporary, 0o600)
    os.replace(temporary, path)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--config",
        type=Path,
        default=Path.home() / ".codex" / "config.toml",
    )
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--auth", choices=["keychain", "dpapi"], default="keychain",
                        help="keychain = macOS Keychain (default), dpapi = Windows DPAPI-encrypted key file")
    parser.add_argument("--key-file", default="", help="DPAPI key file path (Windows only)")
    args = parser.parse_args()

    config = args.config.expanduser().resolve()
    original = config.read_text(encoding="utf-8") if config.exists() else ""
    merged = merge_config(original, args.auth, args.key_file)

    if args.dry_run:
        print(merged, end="")
        return 0

    backup = None
    if config.exists():
        backup_dir = config.parent / "backups"
        backup_dir.mkdir(parents=True, exist_ok=True)
        timestamp = time.strftime("%Y-%m-%dT%H%M%S")
        backup = backup_dir / f"config.toml.pre-agentrouter.{timestamp}"
        shutil.copy2(config, backup)
        os.chmod(backup, 0o600)

    write_atomic(config, merged)
    print(f"CONFIG={config}")
    print(f"BACKUP={backup if backup else 'none (new configuration)'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
