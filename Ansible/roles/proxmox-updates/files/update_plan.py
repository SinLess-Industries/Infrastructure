#!/usr/bin/env python3
"""Proxmox | Guarded Updates: read a local APT simulation, never install."""
import hashlib
import json
import re
import subprocess
import sys


def major(version):
    result = re.match(r"^(?:\d+:)?(\d+)", version)
    return result[1] if result else None


def plan(raw, held):
    changes = []
    for line in raw.splitlines():
        if line.startswith(("Remv ", "Purg ")):
            raise ValueError("APT would remove a package.")
        if line.startswith("Inst "):
            match = re.match(r"^Inst (\S+)(?: \[([^\]]+)\])? \((\S+)", line)
            if not match:
                raise ValueError("Unrecognized APT simulation output.")
            pkg, old, new = match.groups()
            if pkg.split(":")[0] in held:
                raise ValueError(f"APT would modify held package {pkg}.")
            if old and subprocess.run(["dpkg", "--compare-versions", new, "lt", old],
                                      check=False).returncode == 0:
                raise ValueError(f"APT would downgrade {pkg}.")
            if pkg.split(":")[0] in {"pve-manager", "proxmox-ve"} and (
                    old is None or major(old) is None or major(old) != major(new)):
                raise ValueError(f"APT would install or cross a Proxmox major version for {pkg}.")
            changes.append((pkg, old or "", new))
    changes.sort()
    encoded = json.dumps(changes, separators=(",", ":")).encode()
    return {"changes": changes, "sha256": hashlib.sha256(encoded).hexdigest()}


def main():
    held = {p.split(":")[0] for p in subprocess.check_output(
        ["apt-mark", "showhold"], text=True).split()}
    text = subprocess.check_output(
        ["apt-get", "-s", "--no-remove", "--with-new-pkgs", "upgrade"], text=True)
    print(json.dumps(plan(text, held)))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        print(f"Update plan rejected: {exc}", file=sys.stderr)
        sys.exit(1)
