"""Write synthetic 0.38 stores in the migration harness's temporary directory."""

import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys


def encrypt(data, key, iv):
    # Use macOS LibreSSL independently of the importer's CommonCrypto code.
    return subprocess.check_output(
        ["/usr/bin/openssl", "enc", f"-aes-{len(key) * 8}-cbc", "-nosalt",
         "-K", key.hex(), "-iv", iv.hex()],
        input=data,
    )


root = Path(sys.argv[1])
config = json.dumps({
    "currentProfileId": "work",
    "profiles": [
        {"id": "home", "name": "Home", "settings": {"apiKey": "fixture-home"}},
        {
            "id": "work",
            "name": "Work",
            "settings": {
                "selectedModel": "openai::fixture",
                "models": [{"id": "fixture", "provider": "openai"}],
                "settingsCorrect": {
                    "presets": [{"id": "correction", "name": "Fix", "hotkey": "Command+Shift+L"}],
                },
            },
        },
    ],
}, separators=(",", ":")).encode()

iv = os.urandom(16)
for name, salt in [("previous.json", ",".join(map(str, iv)).encode()), ("config.json", iv)]:
    key = hashlib.pbkdf2_hmac("sha512", b"fixlang-secure-encryption-key", salt, 10000, 32)
    (root / name).write_bytes(iv + b":" + encrypt(config, key, iv))

key = hashlib.pbkdf2_hmac("sha1", b"fixture-password", b"saltysalt", 1003, 16)
for name, value in [
    ("openai-api-key.work.enc", b"fixture-openai"),
    ("openrouter-provisioning.enc", b"fixture-admin"),
    ("bedrock-secret-key.home.enc", b"fixture-bedrock"),
    ("openai-api-key.enc", b"fixture-router"),
]:
    (root / name).write_bytes(base64.b64encode(b"v10" + encrypt(value, key, b" " * 16)))

logs = root / "logs" / "2026-11-01"
logs.mkdir(parents=True)
(logs / "fixlang.jsonl").write_bytes(b'{"event":"fixture"}\n')
(root / "locale.json").write_bytes(b'{"locale":"ja"}')
