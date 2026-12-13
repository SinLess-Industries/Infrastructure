#!/usr/bin/env python3
"""Atomically keep the latest staging test result per enrolled application."""
import os
import pathlib
import re
import sys
import tempfile
import time

APPS = frozenset("private-docs public-docs homepage qdrant opencost nats netbox semaphore longhorn kiali keda falco velero external-secrets cert-manager".split())

def report(root, app, revision, result):
    if app not in APPS or not re.fullmatch(r"[0-9a-f]{64}", revision) or result not in {"pass", "fail"}:
        raise ValueError("invalid promotion result")
    root.mkdir(mode=0o755, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=root, delete=False, mode="w") as f:
        path = pathlib.Path(f.name)
        f.write(f'homelab_staging_app_release_failed{{app="{app}"}} {int(result == "fail")}\n')
        f.write(f'homelab_staging_app_release_decision_timestamp_seconds{{app="{app}"}} {int(time.time())}\n')
        f.write(f'homelab_staging_app_release_revision_info{{app="{app}",revision="{revision}"}} 1\n')
    os.chmod(path, 0o644)
    path.replace(root / f"independent-{app}.prom")

if __name__ == "__main__":
    report(pathlib.Path("/var/lib/staging-release-gate"), *sys.argv[1:])
