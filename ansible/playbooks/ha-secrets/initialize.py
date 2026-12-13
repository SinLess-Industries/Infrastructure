#!/usr/bin/env python3
"""Initialize one isolated service and atomically replace its encrypted active record."""
import argparse
import fcntl
import json
import os
import ssl
import subprocess
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlsplit


ROOT = Path(__file__).resolve().parents[3]
FILES = {"vault": "vault-recovery.sops.yaml", "consul": "consul-management.sops.yaml"}


def encrypt(data, target):
    return subprocess.run(
        ["sops", "--config", str(ROOT / ".sops.yaml"), "encrypt",
         "--filename-override", str(target.relative_to(ROOT)),
         "--input-type", "json", "--output-type", "yaml", "/dev/stdin"],
        cwd=ROOT, input=json.dumps(data).encode(), check=True, stdout=subprocess.PIPE,
    ).stdout


def write_private(path, data):
    with path.open("xb") as f:
        f.write(data)
        f.flush()
        os.fsync(f.fileno())


def run(args):
    uri = urlsplit(args.url)
    port = 8200 if args.service == "vault" else 8501
    if (uri.scheme != "https" or uri.port != port or uri.hostname != args.expect_hostname
            or uri.username or uri.path not in ("", "/") or uri.query or uri.fragment):
        raise SystemExit("Use the exact isolated target hostname and HTTPS service port.")
    if args.confirm != f"initialize {args.service} {args.expect_hostname}":
        raise SystemExit("Fresh initialization requires exact target confirmation.")
    archive = args.archive_dir.resolve()
    if archive == ROOT or ROOT in archive.parents:
        raise SystemExit("Encrypted archive must be outside the checkout.")
    if not archive.is_dir() or archive.stat().st_mode & 0o077:
        raise SystemExit("Use an existing owner-only archive directory.")
    target = ROOT / "secret-configs" / FILES[args.service]
    if target.is_symlink() or (target.exists() and not target.is_file()):
        raise SystemExit("Unexpected recovery file type.")
    # Never follow redirects or environment proxies with recovery credentials.
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            return None
    opener = urllib.request.build_opener(
        urllib.request.ProxyHandler({}), NoRedirect(),
        urllib.request.HTTPSHandler(context=ssl.create_default_context(cafile=args.ca)),
    )

    def call(path, method="GET", data=None, token=None, token_header="X-Consul-Token"):
        headers = {"Content-Type": "application/json"}
        if token:
            headers[token_header] = token
        request = urllib.request.Request(
            args.url.rstrip("/") + path, headers=headers, method=method,
            data=json.dumps(data).encode() if data is not None else None,
        )
        with opener.open(request, timeout=15) as response:
            return json.load(response)

    with (archive / ".initialize.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if args.service == "vault" and call("/v1/sys/init").get("initialized") is not False:
            raise SystemExit("Vault already initialized. Use restore or recovery, not fresh initialization.")
        if args.service == "consul" and not call("/v1/status/leader"):
            raise SystemExit("Consul has no leader. Verify all three servers before bootstrap.")
        # Fail before cluster initialization if SOPS, recipients, or archive writes don't work.
        encrypt({"preflight": True}, target)
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")
        if target.exists():
            status = subprocess.check_output(["sops", "filestatus", str(target)])
            if not json.loads(status).get("encrypted"):
                raise SystemExit("Existing recovery record is not SOPS encrypted.")
            write_private(archive / f"{stamp}-previous-{target.name}", target.read_bytes())
        # If an API request times out, never retry blindly: initialization may have happened.
        if args.service == "vault":
            result = call("/v1/sys/init", "PUT", {"secret_shares": 5, "secret_threshold": 3})
            record = {"unseal_keys": result["keys_base64"], "unseal_threshold": 3,
                      "initial_root_token": result["root_token"]}
            if len(record["unseal_keys"]) != 5 or not record["initial_root_token"]:
                raise SystemExit("Unexpected Vault response. Do not rerun initialization.")
        else:
            result = call("/v1/acl/bootstrap", "PUT")
            record = {"SecretID": result["SecretID"], "AccessorID": result["AccessorID"]}
            if not all(record.values()):
                raise SystemExit("Unexpected Consul bootstrap response. Do not retry.")
        ciphertext = encrypt(record, target)
        # Always keep an encrypted new copy before changing the active record.
        saved = archive / f"{stamp}-new-{target.name}"
        write_private(saved, ciphertext)
        if args.service == "vault":
            for share in record["unseal_keys"][:record["unseal_threshold"]]:
                state = call("/v1/sys/unseal", "PUT", {"key": share})
            if state.get("sealed") is not False:
                raise SystemExit("New Vault shares did not unseal the node; kept new encrypted record in archive.")
            result = call("/v1/auth/token/lookup-self", token=record["initial_root_token"],
                          token_header="X-Vault-Token")
            if "root" not in result.get("data", {}).get("policies", []):
                raise SystemExit("New Vault root token was not verified; kept new encrypted record in archive.")
        if args.service == "consul":
            found = call("/v1/acl/token/self", token=record["SecretID"])
            if found.get("AccessorID") != record["AccessorID"]:
                raise SystemExit("Consul token not verified; kept new encrypted record in archive.")
        tmp = target.with_name(f".{target.name}.{stamp}.tmp")
        write_private(tmp, ciphertext)
        os.replace(tmp, target)
        print(f"Updated encrypted {target.name}; verify offsite backups before retiring old keys.")


if __name__ == "__main__":
    os.umask(0o077)
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("service", choices=FILES)
    p.add_argument("--url", required=True)
    p.add_argument("--ca", required=True)
    p.add_argument("--archive-dir", type=Path, required=True)
    p.add_argument("--expect-hostname", required=True)
    p.add_argument("--confirm", required=True)
    run(p.parse_args())
