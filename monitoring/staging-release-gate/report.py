#!/usr/bin/env python3
"""Record one release decision without including content or credentials."""
import pathlib, re, sys
revision, result = sys.argv[1:]
assert re.fullmatch(r"[0-9a-f]{64}", revision) and result in {"pass", "fail"}
p = pathlib.Path("/var/lib/staging-release-gate")
p.mkdir(mode=0o755, exist_ok=True)
with __import__("tempfile").NamedTemporaryFile(dir=p, delete=False, mode="w") as f:
    f.write(f'homelab_staging_release_failed{{app="private-docs",revision="{revision}"}} {int(result=="fail")}\n')
    name=f.name
pathlib.Path(name).chmod(0o644)
pathlib.Path(name).replace(p / "private-docs-release.prom")
