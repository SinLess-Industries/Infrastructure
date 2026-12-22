#!/usr/bin/env python3
"""Apply a fresh, reviewed create/start/no-op RKE2 VM plan, never replace."""
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys


def check_plan(plan, cfg):
    expected = cfg["nodes"]
    rows = [r for r in plan["resource_changes"] if r["mode"] == "managed"]
    if len(rows) != len(expected) or not cfg["start_nodes"]:
        raise ValueError("Require the exact reviewed running VM layout")
    modes, seen = set(), set()
    for r in rows:
        c = r["change"]
        a, b = c.get("after") or {}, c.get("before") or {}
        name = a.get("name")
        x = expected.get(name)
        if not x or name in seen or r["type"] != "proxmox_vm_qemu":
            raise ValueError("Unexpected VM identity")
        if r["address"] != f'module.debian13_node[{json.dumps(name)}].proxmox_vm_qemu.this':
            raise ValueError("Unexpected Terraform address")
        mode = tuple(c["actions"])
        # Telmate refresh can reintroduce an all-unset startup block. Treat an
        # exact normalization with everything else unchanged as a no-op; never
        # send those cosmetic updates in place of a real power-on.
        if (mode == ("update",)
            and b.get("startup_shutdown") == [{"order": -1, "shutdown_timeout": -1, "startup_delay": -1}]
            and a.get("startup_shutdown") == []
            and a.get("power_state") == b.get("power_state") == "running"
            and all(a.get(k) == b.get(k) for k in (a.keys() | b.keys()) - {"startup_shutdown"})):
            mode = ("no-op",)
        modes.add(mode)
        if mode not in {("create",), ("update",), ("no-op",)} or c.get("replace_paths"):
            raise ValueError("Delete, replace, or unexpected operation")
        if (
            a.get("vmid") != x["vm_id"]
            or a.get("target_node") != x["target_node"]
            or a.get("clone_id") != x["template_id"]
            or a.get("power_state") != "running"
            or a.get("start_at_node_boot") is not False
            or a.get("protection") is not True
            or a.get("memory") != x["memory_mib"]
            or a.get("ciuser") != cfg["bootstrap_user"]
            or a.get("ipconfig0") != f'ip={x["ipv4_cidr"]},gw={x["gateway"]}'
            or a.get("nameserver", "").split() != cfg["dns_servers"]
            or set(a.get("sshkeys", "").splitlines()) != set(cfg["ssh_public_keys"])
        ):
            raise ValueError("Unexpected guest configuration")
        cpu = a.get("cpu") or []
        net = a.get("network") or []
        disk = {d["slot"]: d for d in a.get("disk", [])}
        if (len(cpu) != 1 or cpu[0].get("cores") != x["cores"]
            or len(net) != 1 or net[0].get("bridge") != x["bridge"]
            or set(disk) != {"scsi0", "ide0"} or disk["scsi0"].get("type") != "disk"
            or disk["scsi0"].get("size") != f'{x["disk_gib"]}G'
            or disk["ide0"].get("type") != "cloudinit"
            or any(v.get("storage") != x["storage"] for v in disk.values())):
            raise ValueError("Unexpected CPU, NIC, storage pool, or disk layout")
        if mode == ("update",):
            defaults = [{"order": -1, "shutdown_timeout": -1, "startup_delay": -1}]
            changed = {k for k in a.keys() | b.keys() if a.get(k) != b.get(k)}
            if b.get("startup_shutdown") == defaults and a.get("startup_shutdown") == []:
                changed.discard("startup_shutdown")
            if changed != {"power_state"} or b.get("power_state") != "stopped":
                raise ValueError("An existing guest may only be powered on")
        seen.add(name)
    if ("create",) in modes and modes != {("create",)}:
        raise ValueError("Mixed fresh provisioning and existing guests must be reconciled separately")
    return modes == {("no-op",)}


def main():
    raw, digest, wrapper = sys.argv[1:]
    if not re.fullmatch(r"[0-9a-f]{64}", digest):
        raise ValueError("Require a reviewed SHA-256 digest")
    d = Path(raw).expanduser().resolve(strict=True)
    base = (Path.home() / ".cache/sinless-kubernetes-proxmox").resolve(strict=True)
    plan = d / "proposed.tfplan"
    if d.parent != base or not re.fullmatch(r"plan-[a-z0-9_]+", d.name):
        raise ValueError("Require a managed plan directory")
    for p in (d, plan):
        s = p.lstat()
        if p.is_symlink() or s.st_uid != os.getuid() or stat.S_IMODE(s.st_mode) & 0o077:
            raise ValueError("Plan and directory must be private and user-owned")
    if hashlib.sha256(plan.read_bytes()).hexdigest() != digest:
        raise ValueError("Saved plan digest does not match")
    env = {k: v for k, v in os.environ.items() if not k.startswith(("TF_CLI_ARGS", "TF_LOG")) and k != "TF_WORKSPACE"}
    env["TF_DATA_DIR"] = str(d / "terraform-data")
    cmd = [sys.executable, str(Path(wrapper).resolve(strict=True)), "--stack=kubernetes-proxmox"]
    doc = json.loads(subprocess.check_output(cmd + ["show", "-json", str(plan)], env=env))
    noop = check_plan(doc, json.load(sys.stdin)["terraform"])
    if hashlib.sha256(plan.read_bytes()).hexdigest() != digest:
        raise ValueError("Saved plan changed during review")
    if noop:
        print("Terraform already has the reviewed running guests; no apply needed.")
        return
    fd = os.open(d / "rke2-workflow-apply.log", os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "wb") as out:
        r = subprocess.run(cmd + ["apply", "-input=false", "-no-color", "-lock-timeout=2m", "-parallelism=1", str(plan)],
                           env=env, stdout=out, stderr=subprocess.STDOUT)
    if r.returncode:
        raise ValueError("Terraform stopped; inspect the private apply log before retrying")
    print("Applied the reviewed Terraform provisioning or power-on plan.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, KeyError, IndexError, TypeError, subprocess.CalledProcessError) as exc:
        raise SystemExit(f"RKE2 Terraform guard stopped: {exc}")
