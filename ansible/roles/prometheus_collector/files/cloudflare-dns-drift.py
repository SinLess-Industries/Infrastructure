#!/usr/bin/env python3
"""Read-only DNS inventory comparison; never logs record values or credentials."""
from collections import Counter, defaultdict
from http.server import BaseHTTPRequestHandler, HTTPServer
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile
import time
from urllib.request import Request, urlopen

ZONES = {
    "aerealith.com": "e636b883a817fa8059ac71b34d6047bf",
    "endless-codex.com": "684107e85c5dfd7d26dfe7ece8a24cae",
    "mobiusinfernium.com": "abb3e1349f99542249d94cc6acf36c9f",
    "sinlessindustries.com": "69b326b579d8433b687a3f809cd7037c"
}
GITHUB = "https://api.github.com/repos/SinLess-Industries/Infrastructure/commits/main"
RAW = "https://raw.githubusercontent.com/SinLess-Industries/Infrastructure"
STATE = Path("/var/lib/cloudflare-dns-drift")
TOKEN = Path("/etc/cloudflare-dns-drift/token")
KEYS = {"zone_id", "name", "type", "content", "ttl", "priority", "proxied",
        "comment", "tags", "settings", "data", "private_routing"}
FQDN_TYPES = {"CNAME", "MX", "NS", "PTR", "DNAME"}

def get(url, headers=None):
    req = Request(url, headers={"User-Agent": "sinless-dns-drift/1", **(headers or {})})
    with urlopen(req, timeout=15) as response:
        return response.read(2_000_000)

def without_comment(line):
    return re.split(r'\s+(?:#|//)', line, maxsplit=1)[0].strip()

def parse(text):
    # Strict literal subset of records.tf. Unsupported syntax is a check failure,
    # never treated as an empty record set. Keep dynamic records out of this file.
    head = re.compile(r'resource "cloudflare_dns_record" "[^"]+" \{')
    out, row = [], None
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith(("#", "//")):
            continue
        if row is None and head.fullmatch(line):
            row = {}
        elif line == "}" and row is not None:
            if not {"name", "type", "ttl", "zone_id"} <= row.keys():
                raise ValueError("Incomplete record declaration")
            out.append(row)
            row = None
        elif row is not None and (m := re.fullmatch(r"(\w+)\s*=\s*(.+)", line)):
            key, val = m.groups()
            if key not in KEYS or key in row:
                raise ValueError("Unknown or duplicate attribute")
            if key == "zone_id" and without_comment(val) == "local.zone_id":
                row[key] = None
            elif key == "settings" and (s := re.fullmatch(r"\{\s*(.*?)\s*\}", val)):
                row[key] = {}
                for item in filter(None, s.group(1).split(",")):
                    setting, flag = re.fullmatch(r"\s*([a-z0-9_]+)\s*=\s*(true|false)\s*", item).groups()
                    row[key][setting] = flag == "true"
            else:
                value, end = json.JSONDecoder().raw_decode(val)
                if val[end:].strip() and not val[end:].strip().startswith(("#", "//")):
                    raise ValueError("Unsupported record expression")
                if isinstance(value, str):
                    if re.search(r"(?<![$%])[$%]\{", value):
                        raise ValueError("Dynamic expressions not supported")
                    value = value.replace("$\u0024{", "$\u007b").replace("%%{", "%{")
                row[key] = value
        else:
            raise ValueError("Unsupported Terraform syntax")
    if row is not None:
        raise ValueError("Unterminated Terraform block")
    return out

def live(zone, read_token):
    out, total = [], None
    for page in range(1, 101):
        url = f"https://api.cloudflare.com/client/v4/zones/{zone}/dns_records?page={page}&per_page=100"
        data = json.loads(get(url, {"Authorization": "Bearer " + read_token}))
        if not data.get("success") or not isinstance(data.get("result"), list):
            raise ValueError("Cloudflare response was not a successful list")
        info = data["result_info"]
        if total is None:
            total = info["total_count"]
        if info["total_count"] != total:
            raise ValueError("Cloudflare inventory changed during pagination")
        out += data["result"]
        if page >= info["total_pages"]:
            if len(out) != total or len({x["id"] for x in out}) != total:
                raise ValueError("Cloudflare inventory is incomplete")
            return out
    raise ValueError("Unexpected Cloudflare page count")

def key(r, zone):
    name = r["name"].lower().rstrip(".")
    if name == "@":
        name = zone
    elif not (name == zone or name.endswith("." + zone)):
        name += "." + zone
    return r["type"].upper(), name

def fingerprint(r, typ):
    content = r.get("content")
    if typ in FQDN_TYPES and isinstance(content, str):
        content = content.lower().rstrip(".")
    return json.dumps((content, r.get("ttl"), bool(r.get("proxied")),
        r.get("priority") if typ in {"MX", "SRV", "URI"} else None,
        r.get("comment") or "", sorted(r.get("tags") or []),
        sorted(k for k,v in (r.get("settings") or {}).items() if v),
        r.get("data") or {}, bool(r.get("private_routing"))), sort_keys=True)

def compare(zone, expected, observed):
    desired, real, owned = defaultdict(Counter), defaultdict(Counter), 0
    for rec in expected:
        k = key(rec, zone)
        desired[k][fingerprint(rec, k[0])] += 1
    for rec in observed:
        k = key(rec, zone)
        if rec["type"] == "TXT" and k[1].split(".")[0] == "_acme-challenge" and k not in desired:
            continue
        if rec.get("meta", {}).get("read_only"):
            owned += 1
            continue
        real[k][fingerprint(rec, k[0])] += 1
    changes = []
    for typ, name in sorted(desired.keys() | real.keys()):
        k = (typ, name)
        missing = desired[k] - real[k]
        extra = real[k] - desired[k]
        gone, added = sum(missing.values()), sum(extra.values())
        changed = min(gone, added)
        revision = hashlib.sha256(repr((sorted(missing.items()), sorted(extra.items()))).encode()).hexdigest()[:12]
        for kind, count in (("changed", changed), ("missing", gone - changed), ("extra", added - changed)):
            if count:
                changes.append((typ, name, kind, count, revision))
    return changes, owned

def labels(**values):
    return "{" + ",".join(f"{k}={json.dumps(v, ensure_ascii=False)}" for k,v in values.items()) + "}"

def atomic(path, value):
    with tempfile.NamedTemporaryFile(dir=path.parent, mode="w", delete=False) as fh:
        fh.write(value)
    os.chmod(fh.name, 0o644)
    os.replace(fh.name, path)

def check():
    now = int(time.time())
    stamp_path = STATE / "success.json"
    stamps = json.loads(stamp_path.read_text()) if stamp_path.exists() else {}
    rows, failure = [], False
    commit, token = None, None
    try:
        # Use one immutable GitHub revision for the entire run.
        commit = json.loads(get(GITHUB))["sha"]
        if not re.fullmatch(r"[0-9a-f]{40}|[0-9a-f]{64}", commit):
            raise ValueError("Invalid commit ID")
        token = TOKEN.read_text().strip()
        if not token:
            raise ValueError("Empty read token")
    except Exception as exc:
        print(f"Source/credential check failed: {type(exc).__name__}", file=sys.stderr)
        commit = None
    for zone, zid in ZONES.items():
        lbl = labels(zone=zone)
        try:
            if commit is None:
                raise ValueError("No verified Git revision or credentials")
            root = f"{RAW}/{commit}/terraform/environments/cloudflare-dns/{zone}"
            expected = parse(get(root + "/records.tf").decode())
            if zid not in get(root + "/backend.tf").decode():
                raise ValueError("Unexpected zone ID in Git")
            changes, owned = compare(zone, expected, live(zid, token))
            for typ, name, kind, count, revision in changes:
                detail = labels(zone=zone, record=name, record_type=typ, drift_kind=kind, fingerprint=revision)
                rows.append(f"homelab_dns_drift_record{detail} {count}")
            rows += [f"homelab_dns_drift_count{lbl} {sum(x[3] for x in changes)}",
                     f"homelab_dns_cloudflare_owned_count{lbl} {owned}",
                     f"homelab_dns_drift_check_ok{lbl} 1"]
            stamps[zone] = now
            print(f"{zone}: {len(expected)} Terraform records, {owned} Cloudflare-owned, {len(changes)} differences")
        except Exception as exc:
            failure = True
            rows.append(f"homelab_dns_drift_check_ok{lbl} 0")
            print(f"{zone}: check failed ({type(exc).__name__})", file=sys.stderr)
        rows.append(f"homelab_dns_drift_last_success_seconds{lbl} {stamps.get(zone, 0)}")
    atomic(stamp_path, json.dumps(stamps))
    atomic(STATE / "metrics", "\n".join(rows) + "\n")
    print(f"Baseline revision: {commit or 'unavailable'}")
    return int(failure)

class Metrics(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_GET(self):
        if self.path != "/metrics":
            self.send_error(404)
            return
        try:
            data = (STATE / "metrics").read_bytes()
        except FileNotFoundError:
            self.send_error(503)
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; version=0.0.4; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

if __name__ == "__main__":
    if sys.argv[1:] == ["serve"]:
        with HTTPServer(("127.0.0.1", 9929), Metrics) as server:
            server.serve_forever()
    elif sys.argv[1:] == ["check"]:
        sys.exit(check())
    else:
        sys.exit("Choose check or serve")
