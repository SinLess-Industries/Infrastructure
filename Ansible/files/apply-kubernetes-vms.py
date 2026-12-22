#!/usr/bin/env python3
"""Apply only a reviewed, create-only plan for the defined stopped Kubernetes VMs."""
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys


def main():
    if len(sys.argv) != 4:
        raise SystemExit("Usage: apply-kubernetes-vms.py PLAN_DIR SHA256 SOPS_WRAPPER")
    raw, digest, wrapper = sys.argv[1:]
    if not re.fullmatch(r"[0-9a-f]{64}", digest):
        raise SystemExit("A lowercase SHA-256 of the approved plan is required.")
    d = Path(raw).expanduser().resolve(strict=True)
    base = (Path.home() / ".cache/sinless-kubernetes-proxmox").resolve(strict=True)
    if d.parent != base or not re.fullmatch(r"plan-[a-z0-9_]+", d.name):
        raise SystemExit("Plan must be a generated Kubernetes plan directory.")
    path = d / "proposed.tfplan"
    for file in [d, path]:
        info = file.lstat()
        if file.is_symlink() or info.st_uid != os.getuid() or (stat.S_IMODE(info.st_mode) & 0o077):
            raise SystemExit("Plan and its working directory must be owned and private.")
    if not path.is_file() or hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise SystemExit("The reviewed plan digest no longer matches.")
    expected = json.load(sys.stdin)["terraform"]["nodes"]
    env = os.environ.copy()
    for k in tuple(env):
        if k.startswith(("TF_CLI_ARGS", "TF_LOG")) or k == "TF_WORKSPACE":
            del env[k]
    env["TF_DATA_DIR"] = str(d / "terraform-data")
    cli = [sys.executable, str(Path(wrapper).resolve(strict=True)), "--stack=kubernetes-proxmox"]
    output = subprocess.check_output(cli + ["show", "-json", str(path)], env=env)
    plan = json.loads(output)
    changes = [row for row in plan["resource_changes"] if row["mode"] == "managed"]
    if len(changes) != len(expected) or not expected:
        raise SystemExit("Unexpected number of managed resource changes.")
    seen = set()
    for r in changes:
        c = r["change"]
        after = c["after"] or {}
        n = after.get("name")
        e = expected.get(n)
        if not e or n in seen or r["type"] != "proxmox_vm_qemu" or c["actions"] != ["create"]:
            raise SystemExit("The plan isn't a create-only plan for these Kubernetes guests.")
        if (
            after.get("vmid") != e["vm_id"]
            or after.get("target_node") != e["target_node"]
            or after.get("clone_id") != e["template_id"]
            or after.get("ipconfig0") != "ip=" + e["ipv4_cidr"] + ",gw=" + e["gateway"]
            or after.get("power_state") != "stopped"
            or after.get("start_at_node_boot") is not False
            or after.get("protection") is not True
            or after.get("force_create") is not True
        ):
            raise SystemExit("Unexpected placement, template, address, or guest power/deletion policy.")
        seen.add(n)
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise SystemExit("The saved plan changed during validation.")
    log = d / "apply.log"
    fd = os.open(log, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "wb") as out:
        result = subprocess.run(
            cli + ["apply", "-input=false", "-no-color", "-lock-timeout=2m", "-parallelism=1", str(path)],
            env=env, stdout=out, stderr=subprocess.STDOUT
        )
    if result.returncode:
        raise SystemExit("Terraform reported a failure. Inspect the private plan log before any retry.")
    print(f"Terraform applied the reviewed plan: {len(seen)} stopped guests created.")


if __name__ == "__main__":
    main()
