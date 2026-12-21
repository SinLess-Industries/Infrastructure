#!/usr/bin/env python3
"""Fail closed on candidate whole disks. This program performs read-only probes."""
import glob
import json
import os
from pathlib import Path
import re
import socket
import stat
import subprocess
import sys


def run(args, allowed=(0,)):
    p = subprocess.run(args, capture_output=True, text=True, timeout=20)
    if p.returncode not in allowed:
        raise ValueError(f"{args[0]} probe failed for {args[-1]}")
    return p


def check_row(row, node, api, holder_names, aliases, files, mounts, opened, signatures, probe_status):
    if node.get("type") != "disk" or node.get("ro") != 0 or node.get("rm") != 0:
        raise ValueError("Not a writable non-removable whole disk")
    if node.get("children") or node.get("fstype") or node.get("pttype") or any(node.get("mountpoints") or []):
        raise ValueError("Partition, filesystem, mount, or storage child present")
    if node.get("wwn", "").lower() != row["id"].removeprefix("wwn-").lower() or node.get("size") != row["size_bytes"]:
        raise ValueError("Device identity or capacity changed")
    if not api or api.get("used") not in (None, "unused") or api.get("gpt"):
        raise ValueError("Proxmox reports this disk is used or could not verify it")
    if holder_names or mounts or opened or signatures or probe_status != 2:
        raise ValueError("The disk is mounted, held, open, or has signatures")
    if any(re.search(r"(?<![A-Za-z0-9_.-])" + re.escape(a) + r"(?![A-Za-z0-9_.-])", content)
           for a in aliases for content in files):
        raise ValueError("A current or pending Proxmox config references the disk")


def inspect(expected, machine=None):
    if (machine or socket.gethostname().split(".")[0]) != "pve-04":
        raise ValueError("Refusing to audit any node other than PVE04")
    if os.geteuid() != 0:
        raise ValueError("Root is required for reliable signature and holder checks")
    aliases = {str(p): str(p.resolve()) for p in Path("/dev/disk/by-id").iterdir() if p.is_symlink()}
    devices = json.loads(run(["lsblk", "-J", "-b", "-p", "-o",
        "NAME,KNAME,TYPE,SIZE,FSTYPE,PTTYPE,MOUNTPOINTS,RO,RM,WWN,MODEL"]).stdout)["blockdevices"]
    api = json.loads(run(["pvesh", "get", "/nodes/pve-04/disks/list", "--output-format", "json"]).stdout)
    by_device = {x["devpath"]: x for x in api}
    config_paths = ["/etc/pve/storage.cfg", "/etc/fstab", "/etc/crypttab"]
    config_paths += glob.glob("/etc/pve/nodes/*/qemu-server/*.conf")
    config_paths += glob.glob("/etc/pve/nodes/*/lxc/*.conf")
    if not any("/qemu-server/" in f for f in config_paths):
        raise ValueError("Proxmox guest configurations cannot be enumerated")
    files = [Path(f).read_text() for f in config_paths if Path(f).exists()]
    local_vm_config = [Path(f).read_text() for f in glob.glob("/etc/pve/nodes/pve-04/qemu-server/*.conf")]
    if any(re.search(r"(?m)^hostpci[0-9]+:", f) for f in local_vm_config):
        raise ValueError("Review PCI assignments before touching PVE04 storage")
    seen, audited = set(), []
    if not expected or len(expected) > 20:
        raise ValueError("Review a nonempty explicit disk list")
    if len({x["slot"] for x in expected}) != len(expected):
        raise ValueError("Duplicate SCSI slots")
    for row in expected:
        if not re.fullmatch(r"wwn-0x[0-9a-f]{16,40}", row["id"]):
            raise ValueError("Stable whole-disk WWN required")
        p = "/dev/disk/by-id/" + row["id"]
        device = aliases.get(p)
        if not device or device in seen or not stat.S_ISBLK(os.stat(device).st_mode):
            raise ValueError("A reviewed disk is absent or duplicated")
        seen.add(device)
        n = next((x for x in devices if x["name"] == device), None)
        if not n:
            raise ValueError("Missing whole-disk record")
        name = Path(device).name
        associated = [a for a, target in aliases.items() if target == device] + [device]
        mounts = run(["findmnt", "-rn", "-S", device], allowed=(0,1)).stdout.strip()
        opened = run(["fuser", "-s", "--", device], allowed=(0,1)).returncode == 0
        signatures = json.loads(run(["wipefs", "--no-act", "--json", device]).stdout).get("signatures", [])
        probe = run(["blkid", "-p", device], allowed=(0,2,8)).returncode
        check_row(row, n, by_device.get(device), list(Path("/sys/class/block",name,"holders").iterdir()),
                  associated, files, mounts, opened, signatures, probe)
        audited.append(dict(row, current_device=device, model=n.get("model")))
    return audited


if __name__ == "__main__":
    try:
        print(json.dumps(inspect(json.load(sys.stdin)["disks"]), sort_keys=True))
    except (ValueError, OSError, TypeError, KeyError, subprocess.TimeoutExpired) as exc:
        sys.exit("TrueNAS disk audit refused: " + str(exc))
