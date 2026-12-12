#!/usr/bin/env python3
"""Add the one local target and give its samples an independent HA label."""
import argparse
import os
from pathlib import Path
import stat
import subprocess
import tempfile
import urllib.request
import yaml

JOB = "cloudflare-dns-drift"
CLUSTER = "homelab-dns-drift-pve04"
SCRAPE = {"job_name": JOB, "scrape_interval": "60s",
          "static_configs": [{"targets": ["127.0.0.1:9929"]}]}

def run(path, promtool, reload):
    previous = path.read_bytes()
    config = yaml.safe_load(previous)
    jobs = config["scrape_configs"]
    jobs[:] = [entry for entry in jobs if entry["job_name"] != JOB]
    jobs.append(SCRAPE)
    # Use the existing production remote write, not the self-monitoring writer.
    # Give this single-replica job a separate HA cluster so Mimir cannot drop it.
    writers = config.get("remote_write", [])
    if writers:
        production = [writer for writer in writers if any(
            rule.get("source_labels") == ["job"] and rule.get("regex") == "prometheus"
            and rule.get("action") == "drop" for rule in writer.get("write_relabel_configs", []))]
        if len(production) != 1:
            raise ValueError("Could not uniquely identify the production remote writer")
        rules = production[0]["write_relabel_configs"]
        rules[:] = [rule for rule in rules if rule.get("replacement") != CLUSTER]
        rules.append({"source_labels": ["job"], "regex": JOB, "action": "replace",
                      "target_label": "cluster", "replacement": CLUSTER})
    if yaml.safe_load(previous) == config:
        print("unchanged")
        return
    st = path.stat()
    def write(data):
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
            tmp.write(data)
        os.chmod(tmp.name, stat.S_IMODE(st.st_mode))
        os.chown(tmp.name, st.st_uid, st.st_gid)
        return Path(tmp.name)
    candidate = write(yaml.safe_dump(config, sort_keys=False).encode())
    try:
        subprocess.run([promtool, "check", "config", str(candidate)], check=True,
                       stdout=subprocess.DEVNULL)
        os.replace(candidate, path)
        if reload:
            try:
                subprocess.run(["systemctl", "reload", "prometheus.service"], check=True)
                urllib.request.urlopen("http://127.0.0.1:9090/-/ready", timeout=5).close()
            except Exception:
                os.replace(write(previous), path)
                subprocess.run(["systemctl", "reload", "prometheus.service"], check=True)
                raise
        print("changed")
    finally:
        candidate.unlink(missing_ok=True)

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("path", type=Path)
    p.add_argument("promtool")
    p.add_argument("--reload", action="store_true")
    a = p.parse_args()
    run(a.path, a.promtool, a.reload)
