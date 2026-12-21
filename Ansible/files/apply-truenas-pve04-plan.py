#!/usr/bin/env python3
"""Apply an exact, private, create-only TrueNAS VM plan. Never attach via API."""
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys


def review(plan, cfg):
    rows = [r for r in plan["resource_changes"] if r["mode"] == "managed"]
    if len(rows) != 1 or rows[0]["address"] != "proxmox_vm_qemu.truenas":
        raise ValueError("Expected exactly the reviewed TrueNAS VM")
    ch = rows[0]["change"]
    if ch.get("actions") != ["create"] or ch.get("before") is not None or ch.get("replace_paths"):
        raise ValueError("Refusing any adoption, update, replacement, or deletion")
    a = ch["after"]
    if (
        a.get("vmid") != 9304 or a.get("name") != cfg["name"] or a.get("target_node") != "pve-04"
        or a.get("power_state") != "stopped" or a.get("start_at_node_boot") is not False
        or a.get("protection") is not True or a.get("force_create") is not True
        or a.get("memory") != cfg["memory_mib"] or a.get("boot") != "order=ide2;scsi0"
    ):
        raise ValueError("VM identity or stopped/protected state does not match")
    slots = {d["slot"]: d for d in a.get("disk", [])}
    expected = {"scsi0", "ide2"} | {d["slot"] for d in cfg["disks"]}
    if set(slots) != expected or len(slots) != len(a["disk"]):
        raise ValueError("Unexpected VM disks")
    boot = slots["scsi0"]
    if boot.get("type") != "disk" or boot.get("storage") != "local-lvm" or boot.get("size") != f'{cfg["boot_gib"]}G':
        raise ValueError("Unexpected boot volume")
    iso = slots["ide2"]
    if iso.get("type") != "cdrom" or iso.get("iso") != cfg["iso"]:
        raise ValueError("Unexpected installer ISO")
    if any(slots[d["slot"]].get("type") != "ignore" or slots[d["slot"]].get("disk_file") for d in cfg["disks"]):
        raise ValueError("Raw disk attachments belong only to Ansible")
    net = a.get("network") or []
    cpu = a.get("cpu") or []
    if len(net) != 1 or net[0].get("bridge") != "vmbr0" or len(cpu) != 1 or cpu[0].get("cores") != cfg["cores"]:
        raise ValueError("Unexpected CPU or network")
    if any(a.get(k) for k in ("hostpci", "pci", "pcis")):
        raise ValueError("Controller passthrough is forbidden")


def main():
    raw, sha, wrapper = sys.argv[1:]
    d = Path(raw).expanduser().resolve(strict=True)
    base = (Path.home() / ".cache/sinless-truenas-pve04").resolve(strict=True)
    plan = d / "proposed.tfplan"
    if d.parent != base or not re.fullmatch(r"plan-[a-z0-9_]+", d.name) or not re.fullmatch(r"[a-f0-9]{64}", sha):
        raise ValueError("Require the reviewed plan directory and SHA-256")
    for p in [d, plan]:
        s = p.lstat()
        if p.is_symlink() or s.st_uid != os.getuid() or stat.S_IMODE(s.st_mode) & 0o077:
            raise ValueError("Plan must be private and controller-owned")
    if hashlib.sha256(plan.read_bytes()).hexdigest() != sha:
        raise ValueError("Plan digest mismatch")
    e = {k:v for k,v in os.environ.items() if not k.startswith(("TF_CLI_ARGS", "TF_LOG")) and k != "TF_WORKSPACE"}
    e["TF_DATA_DIR"] = str(d / "terraform-data")
    tf = [sys.executable, str(Path(wrapper).resolve(strict=True)), "--stack=pve04-truenas"]
    doc = json.loads(subprocess.check_output(tf+["show","-json",str(plan)],env=e))
    review(doc, json.load(sys.stdin))
    if hashlib.sha256(plan.read_bytes()).hexdigest() != sha:
        raise ValueError("Plan changed during validation")
    fd = os.open(d / "apply.log", os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd,"wb") as out:
        r = subprocess.run(tf+["apply","-input=false","-no-color","-lock-timeout=2m",str(plan)],
                           env=e,stdout=out,stderr=subprocess.STDOUT)
    if r.returncode != 0:
        raise ValueError("Terraform failed; inspect the private apply log before any retry")
    print("Created the stopped, protected TrueNAS VM without data-disk attachments.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, TypeError, KeyError, subprocess.CalledProcessError) as exc:
        sys.exit(str(exc))
