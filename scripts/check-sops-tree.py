#!/usr/bin/env python3
"""Check tracked SOPS files for plaintext without loading private keys."""
import json
import re
import subprocess
import sys
from pathlib import Path

import yaml

ENC = re.compile(r"ENC\[AES256_GCM,data:[^,]*,iv:[^,]+,tag:[^,]+,type:[^\]]+\]")

def encrypted(value):
    if isinstance(value, dict):
        return all(encrypted(v) for v in value.values())
    if isinstance(value, list):
        return all(encrypted(v) for v in value)
    return isinstance(value, str) and ENC.fullmatch(value) is not None

def valid(doc, kubernetes):
    if not isinstance(doc, dict):
        return False
    meta = doc.get("sops")
    if not isinstance(meta, dict) or not encrypted(meta.get("mac")):
        return False
    if not meta.get("age") or not meta.get("pgp"):
        return False
    payload = {k: v for k, v in doc.items() if k != "sops"}
    if kubernetes:
        return (payload.get("kind") == "Secret"
                and any(payload.get(k) for k in ("data", "stringData"))
                and all(k not in payload or encrypted(payload[k]) for k in ("data", "stringData")))
    return bool(payload) and encrypted(payload)

def main():
    failed = False
    paths = subprocess.check_output(["git", "ls-files", "-z"]).split(b"\x00")
    for raw in paths:
        name = raw.decode("utf-8", "surrogateescape")
        if name == ".sops.yaml" or not (name.endswith(".sops.yaml") or
                name.startswith(("ansible/", "terraform/")) and name.endswith(".sops.json")):
            continue
        path = Path(name)
        try:
            if path.is_symlink():
                raise ValueError()
            body = path.read_text(encoding="utf-8")
            docs = [json.loads(body)] if name.endswith(".json") else list(yaml.safe_load_all(body))
            if not docs or not all(valid(doc, name.startswith("kubernetes/") and name !=
                    "kubernetes/namespaces/flux-system/secrets/cloudflare-domains.sops.yaml") for doc in docs):
                raise ValueError()
        except (OSError, ValueError, yaml.YAMLError):
            print(f"Not verified as encrypted: {name!r}", file=sys.stderr)
            failed = True
    return int(failed)

if __name__ == "__main__":
    sys.exit(main())
