#!/usr/bin/env python3
"""Create an encrypted local login key without exporting any secret."""
import importlib.util
import json
import os
from pathlib import Path
import pwd
import re
import secrets
import socket
import stat
import subprocess
import sys
import tempfile

shared = Path(__file__).resolve().parents[2] / "infrastructure-ssh-ca/files/ssh-cas.py"
spec = importlib.util.spec_from_file_location("infrastructure_ca", shared)
ca = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ca)
BASENAME = "id_ed25519_sinless777_infrastructure"


def directory(path, private=False):
    s = path.lstat()
    if (not stat.S_ISDIR(s.st_mode) or s.st_uid != os.geteuid()
            or s.st_mode & 0o022 or (private and stat.S_IMODE(s.st_mode) != 0o700)):
        raise ValueError("Unsafe ownership or permissions on a local SSH configuration directory.")


def private_phrase(config, home, recipient_source):
    saved = config / "ssh-sinless777-passphrase.sops.json"
    identity = home / ".config/sops/age/keys.txt"
    if not ca.file_state(identity, private=True):
        raise ValueError("The local SOPS age identity is missing.")
    sops = home / ".local/bin/sops"
    env = {k: v for k, v in os.environ.items() if not k.startswith("SOPS_")}
    env["SOPS_AGE_KEY_FILE"] = str(identity)

    def run(args, data=None):
        proc = subprocess.run(
            [str(sops), "--config", "/dev/null", *args], input=data,
            stdin=subprocess.DEVNULL if data is None else None, stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL, env=env, timeout=30)
        if proc.returncode:
            raise ValueError("SOPS failed to encrypt or decrypt the local login passphrase.")
        return proc.stdout

    if not ca.file_state(saved, private=True):
        if not ca.file_state(recipient_source):
            raise ValueError("The CA SOPS file with the approved public age recipient is missing.")
        recipients = json.loads(recipient_source.read_bytes())["sops"]["age"]
        if len(recipients) != 1 or not re.fullmatch(r"age1[a-z0-9]+", recipients[0]["recipient"]):
            raise ValueError("Expected one approved public age recipient.")
        secret = {"passphrase": secrets.token_urlsafe(40)}
        blob = run(["encrypt", "--age", recipients[0]["recipient"], "--input-type", "json",
                    "--output-type", "json", "/dev/stdin"], json.dumps(secret).encode())
        if not json.loads(blob)["passphrase"].startswith("ENC[AES256_GCM,"):
            raise ValueError("SOPS did not return encrypted passphrase data.")
        with tempfile.NamedTemporaryFile(dir=config, suffix=".json") as stage:
            stage.write(blob)
            stage.flush()
            os.fsync(stage.fileno())
            if json.loads(run(["decrypt", stage.name])) != secret:
                raise ValueError("Encrypted login passphrase verification failed.")
            os.link(stage.name, saved, follow_symlinks=False)
    ca.file_state(saved, private=True)
    value = json.loads(run(["decrypt", str(saved)]))
    if set(value) != {"passphrase"} or not re.fullmatch(r"[A-Za-z0-9_-]{54}", value["passphrase"]):
        raise ValueError("Invalid login passphrase record.")
    return value["passphrase"]


def main():
    account = pwd.getpwuid(os.geteuid())
    if account.pw_name != "sinless777" or socket.gethostname().split(".")[0].lower() != "sinlessdesktop":
        raise ValueError("This role only runs locally as sinless777 on SinLessDesktop.")
    if len(sys.argv) != 3 or sys.argv[1] not in ("create", "inspect"):
        raise ValueError("Expected inspect or create and the SOPS recipient source.")
    os.umask(0o077)
    home = Path(account.pw_dir)
    ssh = home / ".ssh"
    config = home / ".config/sinless-workstation"
    for path in (home, home / ".config", config):
        directory(path, private=(path == config))
    if os.path.lexists(ssh):
        directory(ssh, private=True)
    key = ssh / BASENAME
    pub = key.with_suffix(".pub")
    ks, ps = ca.file_state(key, private=True), ca.file_state(pub)
    if bool(ks) != bool(ps):
        raise ValueError("A partial login keypair already exists; nothing was overwritten.")
    created = False
    if not ks and sys.argv[1] == "create":
        ssh.mkdir(mode=0o700, exist_ok=True)
        directory(ssh, private=True)
        lock = ssh / (BASENAME + ".generation.lock")
        lock.mkdir(mode=0o700)
        linked = []
        try:
            if ca.file_state(key, private=True) or ca.file_state(pub):
                raise ValueError("The login key appeared during generation; nothing was overwritten.")
            phrase = private_phrase(config, home, Path(sys.argv[2]))
            with tempfile.TemporaryDirectory(dir=ssh, prefix=".infrastructure-login-") as temp:
                stage = Path(temp) / BASENAME
                ca.sign_keypair(stage, "login", phrase, comment="sinless777@SinLessDesktop infrastructure login")
                for src, dst in ((stage, key), (stage.with_suffix(".pub"), pub)):
                    os.link(src, dst, follow_symlinks=False)
                    linked.append((dst, src.stat().st_ino))
            ca.file_state(key, private=True)
            ca.file_state(pub)
            ca.encrypted_key_check(key)
            ca.read_public(pub)
            ca.fingerprint(pub)
            created = True
        except (OSError, ValueError, subprocess.SubprocessError):
            for dst, inode in linked:
                if dst.lstat().st_ino == inode:
                    dst.unlink()
            raise
        finally:
            lock.rmdir()
    if ks or created:
        ca.encrypted_key_check(key)
        ca.read_public(pub)
    print(json.dumps({"changed": created, "present": bool(ks or created),
                      "public_key_file": str(pub),
                      "fingerprint": ca.fingerprint(pub) if ks or created else None}))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TypeError, KeyError, subprocess.SubprocessError):
        print("Local SSH login key setup failed; check file ownership, key state, and SOPS access.", file=sys.stderr)
        sys.exit(1)
