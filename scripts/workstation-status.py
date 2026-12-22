#!/usr/bin/env python3
"""Report local disk space, SMART status, temperatures, and NVIDIA GPU usage."""

import csv
import json
from pathlib import Path
import re
import shutil
import subprocess

REPO = Path(__file__).resolve().parents[1]


def output(*args):
    if not shutil.which(args[0]):
        return "", None
    try:
        result = subprocess.run(args, capture_output=True, text=True, timeout=8, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return "", None
    return result.stdout, result.returncode


def json_output(*args):
    raw, code = output(*args)
    try:
        return json.loads(raw), code
    except ValueError:
        return {}, code


def disk_space():
    print("Disk space")
    volumes = {}
    for label, path in (("root", Path("/")), ("home", Path.home()), ("repo", REPO)):
        try:
            volumes.setdefault(path.stat().st_dev, ([], shutil.disk_usage(path)))[0].append(label)
        except OSError:
            print(f"  {label}: unavailable")
    warning = False
    for labels, usage in volumes.values():
        percent = usage.used * 100 // max(1, usage.total)
        warning |= percent >= 85
        print(f"  {', '.join(labels)}: {percent}% used, {usage.free / 2**30:.1f} GiB free"
              + (" [LOW SPACE]" if percent >= 85 else ""))
    return warning


def disk_smart():
    print("Disk SMART")
    if not shutil.which("smartctl"):
        print("  smartctl not installed; disk health not checked")
        return False
    inventory, _ = json_output("lsblk", "--json", "--paths", "--nodeps", "--output", "NAME,TYPE")
    disks = [d["name"] for d in inventory.get("blockdevices", [])
             if d.get("type") == "disk" and re.fullmatch(r"/dev/(?!z?ram)[a-zA-Z0-9_-]+", d.get("name", ""))]
    if not disks:
        print("  No directly attached disks reported")
    warning = False
    for disk in disks:
        data, _ = json_output("smartctl", "-n", "standby", "-H", "-j", disk)
        passed = data.get("smart_status", {}).get("passed")
        if passed is True:
            print(f"  {disk}: passed")
        elif passed is False:
            print(f"  {disk}: SMART FAILURE")
            warning = True
        else:
            print(f"  {disk}: unavailable (permission, standby, or unsupported)")
    return warning


def temperatures():
    print("Temperatures")
    data, _ = json_output("sensors", "-j")
    readings = []
    for chip, features in data.items():
        if not isinstance(features, dict):
            continue
        for label, values in features.items():
            if not isinstance(values, dict):
                continue
            for key, value in values.items():
                match = re.fullmatch(r"(temp[0-9]+)_input", key)
                if match and isinstance(value, (int, float)):
                    limit = values.get(match[1] + "_crit")
                    readings.append((f"{chip}/{label}", value, limit))
    if not readings:
        for sensor in sorted(Path("/sys/class/thermal").glob("thermal_zone*")):
            try:
                label = (sensor / "type").read_text().strip()
                value = int((sensor / "temp").read_text()) / 1000
                readings.append((label, value, None))
            except (OSError, ValueError):
                continue
    if not readings:
        print("  No readable temperature sensors")
    warning = False
    for label, value, limit in readings:
        critical = isinstance(limit, (int, float)) and value >= limit > 0
        warning |= critical
        print(f"  {label}: {value:.1f} C" + (" [AT CRITICAL LIMIT]" if critical else ""))
    return warning


def gpu():
    print("NVIDIA GPU")
    raw, code = output("nvidia-smi",
                       "--query-gpu=name,driver_version,temperature.gpu,utilization.gpu,memory.used,memory.total",
                       "--format=csv,noheader,nounits")
    rows = list(csv.reader(raw.splitlines(), skipinitialspace=True)) if code == 0 else []
    good = [row for row in rows if len(row) == 6]
    if not good:
        print("  NVIDIA metrics unavailable")
    for name, driver, temp, utilization, used, total in good:
        print(f"  {name}: {temp} C, {utilization}% utilization, {used}/{total} MiB, driver {driver}")
    return False


def main():
    warnings = [check() for check in (disk_space, disk_smart, temperatures, gpu)]
    return int(any(warnings))


if __name__ == "__main__":
    raise SystemExit(main())
