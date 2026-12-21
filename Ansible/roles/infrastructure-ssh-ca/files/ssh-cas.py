#!/usr/bin/env python3
"""Provision two local, deliberately separate OpenSSH signing authorities."""

import argparse
import errno
import json
import os
from pathlib import Path
import pty
import pwd
import re
import select
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time

KEYS = {"host": "infrastructure-host-ca", "user": "infrastructure-user-ca"}
OVERLAY = "known_hosts.infrastructure-ca"
KEYGEN = "/usr/bin/ssh-keygen"


def ensure_directory(path, home, create=False):
    if path != home / ".config/sinless-workstation/ssh-ca":
        raise ValueError("The signing directory must be the dedicated path under your home.")
    for part in (home, home / ".config", path.parent, path):
        try:
            st = part.lstat()
        except FileNotFoundError:
            if not create:
                continue
            part.mkdir(mode=0o700)
            st = part.lstat()
        if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.geteuid() or st.st_mode & 0o022:
            raise ValueError("A signing-directory ancestor is a symlink, unowned, or writable by others.")
        if part == path and stat.S_IMODE(st.st_mode) != 0o700:
            raise ValueError("The SSH CA directory must have mode 0700.")


def file_state(path, private=False):
    try:
        st = path.lstat()
    except FileNotFoundError:
        return None
    if not stat.S_ISREG(st.st_mode) or st.st_uid != os.geteuid() or st.st_nlink != 1:
        raise ValueError(f"Unexpected type, owner, or link count for {path.name}.")
    if (private and stat.S_IMODE(st.st_mode) != 0o600) or st.st_mode & 0o022:
        raise ValueError(f"Unsafe permissions on {path.name}.")
    return st


def fingerprint(path):
    result = subprocess.run([KEYGEN, "-l", "-E", "sha256", "-f", str(path)],
                            capture_output=True, text=True, check=True)
    parts = result.stdout.split()
    if len(parts) < 2 or not parts[1].startswith("SHA256:"):
        raise ValueError("Expected a single OpenSSH public key.")
    return parts[1]


def read_public(path):
    fields = path.read_text().split()
    if len(fields) < 2 or fields[0] != "ssh-ed25519" or not re.fullmatch(
            r"[A-Za-z0-9+/=]+", fields[1]):
        raise ValueError(f"{path.name} is not an Ed25519 public key.")
    return " ".join(fields[:2])


def hostnames(raw):
    if (not isinstance(raw, list) or not raw or len(raw) != len(set(raw))
            or any(not isinstance(name, str) or len(name) > 253 or not re.fullmatch(
                r"(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?", name)
                   for name in raw)):
        raise ValueError("Supply a list of unique, exact DNS hostnames without wildcards.")
    return sorted(raw)


def encrypted_key_check(path):
    with path.open("rb") as handle:
        if handle.readline().strip() != b"-----BEGIN OPENSSH PRIVATE KEY-----":
            raise ValueError(f"{path.name} is not an OpenSSH private key.")
    empty_test = subprocess.run([KEYGEN, "-y", "-P", "", "-f", str(path)],
                                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                                text=True, env={**os.environ, "LC_ALL": "C"})
    if empty_test.returncode == 0 or "incorrect passphrase" not in empty_test.stderr.lower():
        raise ValueError(f"Could not verify passphrase protection on {path.name}.")


def inspect(path, home, names):
    ensure_directory(path, home)
    present, missing, public = {}, [], {}
    for kind, base in KEYS.items():
        key, pub = path / base, path / (base + ".pub")
        a, b = file_state(key, private=True), file_state(pub)
        if bool(a) != bool(b):
            raise ValueError(f"Partial key pair for {kind}; recover the existing pair instead of replacing it.")
        if not a:
            missing.append(kind)
            continue
        encrypted_key_check(key)
        present[kind] = fingerprint(pub)
        public[kind] = read_public(pub)
    if len(public) == 2 and public["host"] == public["user"]:
        raise ValueError("The host and user CAs must use different keys.")
    desired = (f"@cert-authority {','.join(names)} {public['host']}\n"
               if "host" in public else None)
    current = None
    overlay = path / OVERLAY
    if file_state(overlay):
        current = overlay.read_text()
        fields = current.split()
        if (len(fields) != 4 or fields[0] != "@cert-authority"
                or "host" not in public or " ".join(fields[2:]) != public["host"]):
            raise ValueError("The trust file was not generated for this host CA; leave it untouched.")
    return {
        "fingerprints": present, "missing": missing,
        "trust_update": desired is None or current != desired,
        "trust_file": str(overlay)
    }


def sign_keypair(path, kind, secret, comment=None):
    # ssh-keygen's interactive prompts receive the passphrase over a private
    # PTY. No passphrase is put in arguments, environment, output, or a file.
    child, fd = pty.fork()
    if child == 0:
        try:
            argv = [KEYGEN, "-q", "-t", "ed25519", "-a", "100",
                    "-C", comment or f"sinless-infrastructure-{kind}-ca", "-f", str(path)]
            os.execve(KEYGEN, argv, {**os.environ, "LC_ALL": "C"})
        finally:
            os._exit(127)
    deadline = time.monotonic() + 45
    data = b""
    pending = [b"(empty for no passphrase):", b"Enter same passphrase again:"]
    waited = False
    try:
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not select.select([fd], [], [], remaining)[0]:
                raise ValueError("Timed out generating an encrypted SSH CA.")
            try:
                part = os.read(fd, 4096)
            except OSError as exc:
                if exc.errno != errno.EIO:
                    raise
                part = b""
            if not part:
                break
            data = (data + part)[-8192:]
            if pending and pending[0] in data:
                pending.pop(0)
                data = b""
                os.write(fd, secret.encode("utf-8") + b"\n")
        _, status = os.waitpid(child, 0)
        waited = True
        if pending or not os.WIFEXITED(status) or os.WEXITSTATUS(status):
            raise ValueError("OpenSSH did not complete interactive encrypted key generation.")
    finally:
        os.close(fd)
        if not waited:
            try:
                os.kill(child, signal.SIGKILL)
            except ProcessLookupError:
                pass
            os.waitpid(child, 0)
    path.chmod(0o600)
    encrypted_key_check(path)
    fingerprint(path.with_name(path.name + ".pub"))


def create(path, home, names, secrets):
    before = inspect(path, home, names)
    for kind in before["missing"]:
        secret = secrets.get(kind)
        if (not isinstance(secret, str) or not 16 <= len(secret) <= 256
                or any(ord(char) < 32 or ord(char) == 127 for char in secret)):
            raise ValueError("Set and confirm a passphrase of 16–256 printable characters for each new CA.")
    if len(before["missing"]) == 2 and secrets["host"] == secrets["user"]:
        raise ValueError("Use different passphrases for the host and user CAs.")
    if not before["missing"] and not before["trust_update"]:
        return {**before, "changed": False}
    ensure_directory(path, home, create=True)
    lock = path / ".generation.lock"
    lock.mkdir(mode=0o700)
    linked = []
    try:
        if inspect(path, home, names) != before:
            raise ValueError("CA state changed during review; preview and retry.")
        with tempfile.TemporaryDirectory(dir=path, prefix=".ca-stage-") as temp:
            stage = Path(temp)
            for kind in before["missing"]:
                sign_keypair(stage / KEYS[kind], kind, secrets[kind])
            for kind in before["missing"]:
                for name in (KEYS[kind], KEYS[kind] + ".pub"):
                    dest = path / name
                    os.link(stage / name, dest, follow_symlinks=False)
                    linked.append((dest, dest.stat().st_ino))
            # The staged hard links still exist; remove them before verifying
            # final file link counts and permissions.
        current_state = inspect(path, home, names)
        if current_state["trust_update"]:
            public = read_public(path / (KEYS["host"] + ".pub"))
            with tempfile.NamedTemporaryFile(dir=path, mode="w", delete=False) as stream:
                temp = Path(stream.name)
                try:
                    stream.write(f"@cert-authority {','.join(names)} {public}\n")
                    stream.flush()
                    os.fchmod(stream.fileno(), 0o600)
                    os.replace(temp, path / OVERLAY)
                finally:
                    temp.unlink(missing_ok=True)
        return {**inspect(path, home, names), "changed": True}
    except (OSError, ValueError, subprocess.CalledProcessError):
        # Only remove files we just linked, never an existing key.
        for dest, inode in linked:
            if dest.is_file() and dest.lstat().st_ino == inode:
                dest.unlink()
        raise
    finally:
        lock.rmdir()


def sops_passphrases(path, home):
    """Decrypt through a pipe; Ansible and argv never receive the passphrases."""
    file_state(path)
    try:
        sealed = json.loads(path.read_bytes())
        if (set(sealed) != {"host", "user", "sops"}
                or not all(isinstance(sealed[kind], str)
                           and sealed[kind].startswith("ENC[AES256_GCM,")
                           for kind in KEYS)
                or not isinstance(sealed["sops"].get("mac"), str)):
            raise ValueError("Expected SOPS ciphertext for both CA passphrases.")
        local_sops = home / ".local/bin/sops"
        sops = str(local_sops) if local_sops.is_file() else shutil.which("sops")
        if not sops:
            raise ValueError("Install SOPS on the development controller before applying.")
        env = {k: v for k, v in os.environ.items() if not k.startswith("SOPS_")}
        identity = home / ".config/sops/age/keys.txt"
        if not file_state(identity, private=True):
            raise ValueError("The local SOPS age identity is missing.")
        env["SOPS_AGE_KEY_FILE"] = str(identity)
        result = subprocess.run(
            [sops, "--config", "/dev/null", "decrypt", "--input-type", "json",
             "--output-type", "json", "--", str(path)],
            env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL, check=False, timeout=30)
        if result.returncode != 0:
            raise ValueError("SOPS decryption failed; verify the age identity and encrypted file.")
        values = json.loads(result.stdout)
        if (not isinstance(values, dict) or set(values) != set(KEYS)
                or any(not isinstance(v, str) or not 16 <= len(v) <= 256
                       or any(ord(c) < 32 or ord(c) == 127 for c in v)
                       for v in values.values())
                or values["host"] == values["user"]):
            raise ValueError("SOPS must contain a distinct strong passphrase for each CA.")
        return values
    except (json.JSONDecodeError, UnicodeError, AttributeError, KeyError,
            TypeError, subprocess.TimeoutExpired):
        raise ValueError("Could not validate or decrypt the CA SOPS file.") from None


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("operation", choices=["inspect", "create", "create-from-sops"])
    cli.add_argument("--directory", required=True)
    cli.add_argument("--hostnames", required=True)
    cli.add_argument("--sops-file", type=Path)
    args = cli.parse_args()
    if os.geteuid() == 0:
        raise ValueError("Only the unprivileged development account may run this helper.")
    os.umask(0o077)
    home = Path(pwd.getpwuid(os.geteuid()).pw_dir)
    names = hostnames(json.loads(args.hostnames))
    path = Path(args.directory)
    if args.operation == "inspect":
        report = inspect(path, home, names)
    elif args.operation == "create-from-sops":
        if args.sops_file is None:
            cli.error("--sops-file is required for create-from-sops")
        report = create(path, home, names, sops_passphrases(args.sops_file, home))
    else:
        report = create(path, home, names, json.load(sys.stdin))
    print(json.dumps(report))


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TypeError, subprocess.CalledProcessError) as exc:
        # No child PTY transcript or key/passphrase bytes are emitted.
        if isinstance(exc, subprocess.CalledProcessError):
            print("SSH key validation failed.", file=sys.stderr)
        else:
            print(f"SSH CA setup stopped: {exc}", file=sys.stderr)
        sys.exit(1)
