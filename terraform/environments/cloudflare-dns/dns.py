#!/usr/bin/env python3
"""One-zone Terraform plan/apply with SOPS-loaded credentials and import checks."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parents[2]
DOMAINS = ["aerealith.com","endless-codex.com","mobiusinfernium.com","sinlessindustries.com"]

def clean_env():
    prefixes = ("AWS_", "CLOUDFLARE_", "TF_VAR_", "TF_LOG", "TF_CLI_ARGS",
                "TF_WORKSPACE", "TF_DATA_DIR", "TF_REATTACH_PROVIDERS")
    return {key: val for key, val in os.environ.items() if not key.startswith(prefixes)}

def secrets(file, keys, env):
    raw = subprocess.check_output(["sops", "--decrypt", "--output-type", "json", file], env=env)
    data = json.loads(raw)
    for key in keys:
        val = data.get(key)
        if not isinstance(val, str) or not val.strip():
            raise ValueError(f"Missing {key} in {file.name}")
    return {key: data[key] for key in keys}

def classify(plan):
    resources = plan.get("resource_changes", [])
    imports = [r["address"] for r in resources if r["change"].get("importing")]
    mutations = [(r["address"], r["change"]["actions"]) for r in resources
                 if r["change"]["actions"] not in (["no-op"], ["read"])]
    if not plan.get("complete", True) or plan.get("errored"):
        raise ValueError("Incomplete or errored plan; not safe to apply.")
    if imports and mutations:
        raise ValueError("Imports must not be mixed with live DNS edits. Review the differences above.")
    return imports, mutations

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["init", "plan", "apply"])
    parser.add_argument("domain", choices=DOMAINS)
    args = parser.parse_args()
    os.umask(0o077)
    env = clean_env()
    for path, keys in [(ROOT / "credentials.sops.yaml", ["CLOUDFLARE_API_TOKEN"]),
                       (REPO / "terraform/credentials/r2-backend.sops.yaml",
                        ["AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY"])]:
        env.update(secrets(path, keys, env))
    env.update(TF_IN_AUTOMATION="1", AWS_EC2_METADATA_DISABLED="true")
    args_prefix = ["terraform", f"-chdir={ROOT / args.domain}"]

    def tf(*cmd, capture=False):
        return subprocess.run([*args_prefix, *cmd], env=env, check=True,
                              stdout=subprocess.PIPE if capture else None).stdout

    tf("init", "-input=false", "-no-color")
    if args.action == "init":
        return
    # Unique private plan directory is outside Git and always cleaned up.
    with tempfile.TemporaryDirectory(prefix="cloudflare-dns-") as tmp:
        target = str(Path(tmp) / "review.tfplan")
        tf("plan", "-input=false", "-no-color", "-lock-timeout=60s", "-out=" + target)
        imports, mutations = classify(json.loads(tf("show", "-json", target, capture=True)))
        print(f"\n{args.domain}: {len(imports)} imports; {len(mutations)} live DNS changes.", flush=True)
        if args.action == "plan" or not (imports or mutations):
            return
        if not sys.stdin.isatty() or input(f"Type {args.domain} to apply this exact plan: ") != args.domain:
            raise ValueError("Not applied: domain confirmation did not match.")
        tf("apply", "-input=false", "-no-color", "-lock-timeout=60s", target)

if __name__ == "__main__":
    try:
        main()
    except (ValueError, subprocess.CalledProcessError, EOFError) as exc:
        raise SystemExit(str(exc)) from None
