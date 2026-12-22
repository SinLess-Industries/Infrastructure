#!/usr/bin/env python3
"""Load the encrypted Terraform provider credentials for a single process."""
import fcntl
import json
import re
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
FIELDS = {
    "CLOUDFLARE_API_TOKEN", "AWS_PROFILE", "AWS_REGION", "AWS_ACCESS_KEY_ID",
    "AWS_SECRET_ACCESS_KEY", "GOOGLE_PROJECT", "GOOGLE_CREDENTIALS",
    "TF_VAR_proxmox_api_url", "TF_VAR_proxmox_api_token_id",
    "TF_VAR_proxmox_api_token_secret",
    "R2_STATE_ACCESS_KEY_ID",
    "R2_STATE_SECRET_ACCESS_KEY",
    "R2_STATE_SESSION_TOKEN",
}

def error(message):
    print(message, file=sys.stderr)
    return 2

def main():
    args = sys.argv[1:]
    stack = ROOT
    managed = {"--stack=kubernetes-proxmox": "kubernetes-proxmox",
               "--stack=pve04-truenas": "pve04-truenas"}
    if args and args[0] in managed:
        stack = ROOT / "stacks" / managed[args[0]]
        args = args[1:]
    if not args:
        return error("Usage: run-with-sops.py --status | TERRAFORM_SUBCOMMAND [ARGS...]")
    sops = shutil.which("sops") or str(Path.home() / ".local/bin/sops")
    env = os.environ.copy()
    env.setdefault("SOPS_AGE_KEY_FILE", str(Path.home() / ".config/sops/age/keys.txt"))
    try:
        result = subprocess.run([sops, "decrypt", "--input-type", "yaml", "--output-type",
                                 "json", str(ROOT / "tfvars.sops.yaml")],
                                capture_output=True, env=env, check=True)
        config = json.loads(result.stdout)
        if not isinstance(config, dict) or set(config) != FIELDS or any(
                not isinstance(value, str) or chr(0) in value for value in config.values()):
            return error("Invalid Terraform credential schema; no values loaded.")
    except (OSError, ValueError, TypeError, subprocess.CalledProcessError):
        return error("Could not read and authenticate the SOPS credentials file.")
    used = {key: value for key, value in config.items()
            if value.strip() not in {"", "NOT_CONFIGURED"}}
    if args == ["--status"]:
        if stack.name == "pve04-truenas":
            return error("Verify the dedicated TrueNAS SOPS file; shared Proxmox status does not apply to this stack.")
        for key in sorted(FIELDS):
            print(f"{key}: {'configured' if key in used else 'not configured'}")
        return 0
    for pair in ({"AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY"},
                 {"TF_VAR_proxmox_api_token_id", "TF_VAR_proxmox_api_token_secret"}):
        if len(pair & used.keys()) == 1:
            return error("A provider credential pair is incomplete; Terraform was not started.")
    if "AWS_PROFILE" in used and "AWS_ACCESS_KEY_ID" in used:
        return error("Choose an AWS profile or access keys, not both.")
    if "GOOGLE_CREDENTIALS" in used:
        try:
            google = json.loads(used["GOOGLE_CREDENTIALS"])
            if not isinstance(google, dict) or google.get("type") != "service_account":
                raise ValueError
        except (TypeError, ValueError):
            return error("GOOGLE_CREDENTIALS must be a service account JSON document.")
    if stack.name == "pve04-truenas":
        token_keys = {"TF_VAR_proxmox_api_token_id", "TF_VAR_proxmox_api_token_secret"}
        for key in token_keys:
            used.pop(key, None)
        if args[0] in {"plan", "apply", "import", "refresh"}:
            try:
                r = subprocess.run([sops, "decrypt", "--input-type", "yaml", "--output-type", "json",
                                    str(stack / "credentials.sops.yaml")],
                                   env=env, capture_output=True, check=True)
                dedicated = json.loads(r.stdout)
                if not isinstance(dedicated, dict) or set(dedicated) != token_keys or any(
                    not isinstance(x, str) or not x.strip() or chr(0) in x for x in dedicated.values()
                ) or not dedicated["TF_VAR_proxmox_api_token_id"].startswith("truenas-pve04@pve!"):
                    return error("Use a distinct scoped TrueNAS Proxmox API token.")
                used.update(dedicated)
            except (OSError, ValueError, subprocess.CalledProcessError):
                return error("The TrueNAS stack needs its separate SOPS Proxmox credential file.")
    if stack.name == "kubernetes-proxmox" and args[0] in {"plan", "apply"} and not {
        "TF_VAR_proxmox_api_token_id", "TF_VAR_proxmox_api_token_secret"
    } <= used.keys():
        return error("The Kubernetes stack needs its dedicated Proxmox token in SOPS; Terraform was not started.")
    if stack != ROOT:
        used = {key: value for key, value in used.items()
                if key.startswith(("R2_STATE_", "TF_VAR_proxmox_api_token_"))}
    r2 = {key: used.pop(key) for key in tuple(used) if key.startswith("R2_STATE_")}
    need_backend = (args[0] not in {"fmt", "validate", "version", "-version", "providers"}
                    and not (args[0] == "init" and "-backend=false" in args))
    if need_backend and not {"R2_STATE_ACCESS_KEY_ID", "R2_STATE_SECRET_ACCESS_KEY"} <= r2.keys():
        return error("R2 backend credentials are not configured. No Terraform state was accessed.")
    if r2:
        if not {"R2_STATE_ACCESS_KEY_ID", "R2_STATE_SECRET_ACCESS_KEY"} <= r2.keys():
            return error("The R2 backend credential pair is incomplete.")
        if any(not re.fullmatch(r"[A-Za-z0-9+/=_\.:-]+", value) for value in r2.values()):
            return error("Invalid R2 backend credential format.")
    terraform = shutil.which("terraform")
    if not terraform:
        return error("Terraform is not on PATH.")
    child = {k: v for k, v in os.environ.items() if not k.startswith(("SOPS_", "TF_LOG"))}
    if "AWS_PROFILE" in used or "AWS_ACCESS_KEY_ID" in used:
        for key in ("AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN", "AWS_PROFILE"):
            child.pop(key, None)
    child.update(used)
    if r2 and need_backend:
        profile = "[sinless-tfstate-r2]\n"
        profile += f"aws_access_key_id = {r2['R2_STATE_ACCESS_KEY_ID']}\n"
        profile += f"aws_secret_access_key = {r2['R2_STATE_SECRET_ACCESS_KEY']}\n"
        if "R2_STATE_SESSION_TOKEN" in r2:
            profile += f"aws_session_token = {r2['R2_STATE_SESSION_TOKEN']}\n"
        fd = os.memfd_create("terraform-r2-profile", os.MFD_CLOEXEC | os.MFD_ALLOW_SEALING)
        try:
            os.write(fd, profile.encode())
            os.lseek(fd, 0, os.SEEK_SET)
            fcntl.fcntl(fd, fcntl.F_ADD_SEALS, fcntl.F_SEAL_WRITE | fcntl.F_SEAL_GROW
                        | fcntl.F_SEAL_SHRINK | fcntl.F_SEAL_SEAL)
            if fd != 101:
                try:
                    os.fstat(101)
                except OSError:
                    os.dup2(fd, 101, inheritable=True)
                else:
                    return error("Terraform backend credential descriptor is already in use.")
            else:
                os.set_inheritable(fd, True)
        finally:
            if fd != 101:
                os.close(fd)
    os.execve(terraform, [terraform, f"-chdir={stack}", *args], child)

if __name__ == "__main__":
    sys.exit(main())
