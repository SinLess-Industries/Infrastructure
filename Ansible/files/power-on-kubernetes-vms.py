#!/usr/bin/env python3
"""Apply only the reviewed power-on plan for the exact existing Kubernetes VMs."""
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
        raise SystemExit("Usage: power-on-kubernetes-vms.py PLAN_DIR SHA256 SOPS_WRAPPER")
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
    tf = json.load(sys.stdin)["terraform"]
    if tf.get("start_nodes") is not True:
        raise SystemExit("The approved configuration does not request startup.")
    expected = tf["nodes"]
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
        before = c["before"] or {}
        n = after.get("name")
        e = expected.get(n)
        if not e or n in seen or r["type"] != "proxmox_vm_qemu" or c["actions"] != ["update"] or c.get("replace_paths"):
            raise SystemExit("The plan is not an in-place-only update for these Kubernetes guests.")
        if (
            after.get("vmid") != e["vm_id"]
            or before.get("vmid") != e["vm_id"]
            or before.get("name") != n
            or before.get("target_node") != e["target_node"]
            or after.get("memory") != e["memory_mib"]
            or after.get("ciuser") != tf["bootstrap_user"]
            or after.get("target_node") != e["target_node"]
            or after.get("clone_id") != e["template_id"]
            or after.get("ipconfig0") != "ip=" + e["ipv4_cidr"] + ",gw=" + e["gateway"]
            or before.get("power_state") != "stopped"
            or after.get("power_state") != "running"
            or after.get("start_at_node_boot") is not False
            or after.get("protection") is not True
            or after.get("force_create") is not True
        ):
            raise SystemExit("Unexpected placement, template, address, or guest power/deletion policy.")
        actual_changes = {key for key in set(before) | set(after) if before.get(key) != after.get(key)}
        # Provider normalizes its all-unset startup block to an empty list.
        # Explicit startup order or automatic host-boot changes are never approved here.
        if (
            "startup_shutdown" in actual_changes
            and before.get("startup_shutdown") == [{"order": -1, "shutdown_timeout": -1, "startup_delay": -1}]
            and after.get("startup_shutdown") == []
            and before.get("start_at_node_boot") is False
            and after.get("start_at_node_boot") is False
        ):
            actual_changes.remove("startup_shutdown")
        allowed = {"power_state"}
        if actual_changes != allowed:
            raise SystemExit("The new plan is not strictly power-on-only.")
        if after.get("nameserver", "").split() != tf["dns_servers"]:
            raise SystemExit("Unreviewed resolver configuration.")
        if set(after.get("sshkeys", "").splitlines()) != set(tf["ssh_public_keys"]):
            raise SystemExit("Unreviewed SSH bootstrap keys.")
        cpu = after.get("cpu") or []
        if len(cpu) != 1 or cpu[0].get("cores") != e["cores"]:
            raise SystemExit("Unreviewed CPU configuration.")
        disk = {x["slot"]:x for x in after.get("disk", [])}
        if set(disk) != {"ide0","scsi0"} or disk["ide0"].get("type") != "cloudinit" or disk["scsi0"].get("type") != "disk":
            raise SystemExit("Unreviewed disk layout.")
        if any(x.get("storage") != e["storage"] for x in disk.values()) or disk["scsi0"].get("size") != f'{e["disk_gib"]}G':
            raise SystemExit("Unexpected storage pool or disk size.")
        seen.add(n)
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise SystemExit("The saved plan changed during validation.")
    from concurrent.futures import ThreadPoolExecutor
    def check_unused(e):
        address = e["ipv4_cidr"].split("/")[0]
        p = subprocess.run(["ping", "-n", "-q", "-c", "2", "-W", "1", address], capture_output=True, timeout=8)
        if p.returncode != 1:
            raise SystemExit("Address answered ping or could not be checked: " + address)
        r = subprocess.run(["ip", "neigh", "show", "to", address], capture_output=True, check=True, timeout=4)
        if b"lladdr" in r.stdout:
            raise SystemExit("Address has a known neighbor; refusing startup: " + address)
    with ThreadPoolExecutor(max_workers=5) as pool:
        list(pool.map(check_unused, expected.values()))
    log = d / "apply-power-on.log"
    fd = os.open(log, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "wb") as out:
        result = subprocess.run(
            cli + ["apply", "-input=false", "-no-color", "-lock-timeout=2m", "-parallelism=1", str(path)],
            env=env, stdout=out, stderr=subprocess.STDOUT
        )
    if result.returncode:
        raise SystemExit("Terraform reported a failure. Inspect the private plan log before any retry.")
    print(f"Terraform applied the reviewed plan: {len(seen)} existing guests powered on.")


if __name__ == "__main__":
    main()
