#!/usr/bin/env python3
"""Encrypted Projects backups and isolated restore tests using Restic."""

import argparse
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import socket
import stat
import subprocess
import sys
import tempfile

DEFAULT_CONFIG = Path.home() / ".config/sinless-workstation/projects-backup.json"
DEFAULT_SOPS = DEFAULT_CONFIG.with_name("offsite-backup.sops.yaml")
TAG = "workstation-projects"
R2_BUCKET = "sinless-industries"
R2_PREFIX = "workstation-backups/sinlessdesktop/projects"


def absolute(value):
    path = Path(value).expanduser()
    if not path.is_absolute():
        raise ValueError("Backup configuration paths must be absolute")
    return path


def read_private(path):
    if path.resolve() != path:
        raise ValueError(f"Refusing a symlinked backup configuration or credential file: {path}")
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    with os.fdopen(fd, "rb") as stream:
        attrs = os.fstat(stream.fileno())
        if not stat.S_ISREG(attrs.st_mode) or attrs.st_uid != os.getuid() or attrs.st_mode & 0o077:
            raise ValueError(f"Keep this file private (0600) and owned by your account: {path}")
        data = stream.read(65537)
        if not data or len(data) > 65536:
            raise ValueError(f"Empty or oversized backup configuration or credential file: {path}")
        return data


def outside(path, source, label):
    path = absolute(path)
    if path.resolve().is_relative_to(source):
        raise ValueError(f"Keep the {label} outside the Projects drive")
    return path


def atomic_private(path, content):
    if path.resolve() != path:
        raise ValueError(f"Refusing a symlinked backup configuration path: {path}")
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    attrs = path.parent.stat()
    if attrs.st_uid != os.getuid() or attrs.st_mode & 0o077:
        raise ValueError("The backup config directory must be private and owned by the workstation user")
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False, mode="wb") as output:
            temporary = Path(output.name)
            os.fchmod(output.fileno(), 0o600)
            output.write(content)
            output.flush()
            os.fsync(output.fileno())
        os.replace(temporary, path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def read_sops(path, source):
    path = outside(path, source, "encrypted backup credentials")
    if not path.exists() and not path.is_symlink():
        return {}
    read_private(path)
    user_sops = Path.home() / ".local/bin/sops"
    sops = str(user_sops) if os.access(user_sops, os.X_OK) else shutil.which("sops")
    if not sops:
        raise ValueError("SOPS is required to use the encrypted offsite backup file")
    result = subprocess.run([sops, "--decrypt", "--output-type", "json", str(path)],
                            capture_output=True, check=False, timeout=30)
    if result.returncode:
        raise ValueError("Could not decrypt the offsite backup file with the workstation's SOPS identity")
    decoded = json.loads(result.stdout)
    if not isinstance(decoded, dict):
        raise ValueError("The offsite SOPS file must contain a flat backup-credential map")
    return decoded


def configure(path, check_only, sops_file):
    # Read one private payload from Ansible stdin, never from argv or Git.
    settings = json.load(sys.stdin)
    home = Path.home().resolve()
    if path.resolve() != path or not path.is_relative_to(home):
        raise ValueError("The managed backup configuration must be outside the checkout in the user home")
    source = absolute(settings.get("source") or home / "Projects")
    if source == Path("/") or source.resolve() != source:
        raise ValueError("Provide a dedicated, non-symlinked Projects path")
    outside(path, source, "backup configuration")
    sops = read_sops(sops_file, source)
    for field in ("account_id", "password"):
        if not settings.get(field) and sops.get(field):
            settings[field] = sops[field]
    if not settings.get("access_key_id") and not settings.get("secret_access_key"):
        for field in ("access_key_id", "secret_access_key", "session_token"):
            if not settings.get(field) and sops.get(field):
                settings[field] = sops[field]
    directory = path.parent
    checked = directory.exists()
    if checked:
        info = directory.stat()
        if not directory.is_dir() or info.st_uid != os.getuid() or info.st_mode & 0o077:
            raise ValueError("The backup config directory must be private and owned by the workstation user")
    existing = read_private(path) if path.exists() else None
    config = json.loads(existing) if existing else {}
    config.setdefault("source", str(source))
    source = absolute(config["source"])
    if source == Path("/") or source.resolve() != source:
        raise ValueError("The configured Projects path must be dedicated and non-symlinked")
    outside(path, source, "backup configuration")
    config.setdefault("host", settings.get("host") or socket.gethostname())
    config.setdefault("restore_directory", str(home / ".local/state/sinless-workstation/restore-tests"))
    targets = config.setdefault("targets", {})
    r2 = targets.setdefault("r2", {})
    account = settings.get("account_id", "")
    if account and not re.fullmatch(r"[0-9A-Fa-f]{32}", account):
        raise ValueError("Cloudflare account ID must be 32 hexadecimal characters")
    if account and r2.get("account_id") and account.lower() != r2["account_id"].lower():
        raise ValueError("Refusing to switch an existing backup to a different Cloudflare account")
    if account:
        r2["account_id"] = account.lower()
    r2.setdefault("account_id", "")
    password_path = directory / "restic-r2-password"
    credential_path = directory / "r2-credentials.json"
    r2.setdefault("password_file", str(password_path))
    r2.setdefault("credentials_file", str(credential_path))
    current_password = outside(r2["password_file"], source, "Restic password file")
    current_credentials = outside(r2["credentials_file"], source, "R2 credentials file")
    supplied_password = settings.get("password", "")
    key_id = settings.get("access_key_id", "")
    key_secret = settings.get("secret_access_key", "")
    session = settings.get("session_token", "")
    if bool(key_id) != bool(key_secret) or (session and not key_id):
        raise ValueError("Supply the R2 access key and secret together")
    if "\n" in supplied_password or "\r" in supplied_password:
        raise ValueError("Restic repository password must be a single line")
    writes = []
    if current_password.exists() or current_password.is_symlink():
        read_private(current_password)
        has_password = True
    elif supplied_password:
        if current_password != password_path:
            raise ValueError("Set a custom Restic password file yourself; Ansible only seeds its default file")
        writes.append((password_path, (supplied_password + "\n").encode()))
        has_password = True
    else:
        has_password = False
    if current_credentials.exists() or current_credentials.is_symlink():
        creds = json.loads(read_private(current_credentials))
        has_keys = bool(creds.get("access_key_id") and creds.get("secret_access_key"))
    elif key_id:
        if current_credentials != credential_path:
            raise ValueError("Set a custom R2 credentials file yourself; Ansible only seeds its default file")
        credentials = {"access_key_id": key_id, "secret_access_key": key_secret}
        if session:
            credentials["session_token"] = session
        writes.append((credential_path, (json.dumps(credentials) + "\n").encode()))
        has_keys = True
    else:
        has_keys = False
    desired = (json.dumps(config, indent=2, sort_keys=True) + "\n").encode()
    if existing != desired:
        writes.append((path, desired))
    if not check_only:
        for destination, contents in writes:
            atomic_private(destination, contents)
    missing = [name for name, ready in (("Cloudflare account ID", r2.get("account_id")),
                                        ("Restic password file", has_password),
                                        ("R2 S3 credentials", has_keys)) if not ready]
    print("CHANGED" if writes else "UNCHANGED")
    if missing:
        print("R2 backup configuration pending: " + ", ".join(missing) + ".")
    else:
        print("R2 configuration inputs are present. No repository initialization or upload was performed.")


def target_settings(config, label, source):
    target = config.get("targets", {}).get(label, {})
    if not target.get("password_file"):
        raise ValueError(f"No password file configured for {label}; see the workstation backup guide")
    password = outside(target["password_file"], source, "Restic password file")
    read_private(password)
    env = {key: value for key, value in os.environ.items()
           if not key.startswith(("RESTIC_", "AWS_"))}
    if label == "r2":
        account = target.get("account_id", "")
        if not re.fullmatch(r"[0-9A-Fa-f]{32}", account):
            raise ValueError("Configure the Cloudflare account ID for the R2 target")
        creds = outside(target["credentials_file"], source, "R2 credentials")
        key = json.loads(read_private(creds))
        for field, variable in (("access_key_id", "AWS_ACCESS_KEY_ID"),
                                ("secret_access_key", "AWS_SECRET_ACCESS_KEY")):
            if not isinstance(key.get(field), str) or not key[field].strip():
                raise ValueError("R2 credential file is missing the S3 access key or secret")
            env[variable] = key[field]
        if key.get("session_token"):
            env["AWS_SESSION_TOKEN"] = key["session_token"]
        return (
            f"s3:https://{account.lower()}.r2.cloudflarestorage.com/{R2_BUCKET}/{R2_PREFIX}",
            password, ["-o", "s3.region=auto", "-o", "s3.bucket-lookup=path"], env
        )
    mount = absolute(target["mount"])
    path = outside(target["repository"], source, "TrueNAS repository")
    if mount.resolve() != mount or not mount.is_mount():
        raise ValueError("TrueNAS target is not mounted; refusing to write a fallback local backup")
    if path.resolve() != path or path == mount or not path.is_relative_to(mount):
        raise ValueError("Choose a dedicated Restic directory inside the TrueNAS mount")
    if source.is_relative_to(mount) or mount.is_relative_to(source):
        raise ValueError("The backup destination must be on a separate volume")
    return str(path), password, [], env


def exclusions(source):
    # ext4 owns this directory; it is not a project and is unreadable to the desktop user.
    result = [source / "lost+found", source / "Infrastructure/Kubernetes/cluster/sops-age.yaml"]
    device = source.stat().st_dev
    for path, dirs, files in os.walk(source, followlinks=False):
        project = Path(path)
        if len(project.relative_to(source).parts) >= 4:
            dirs.clear()
        omit = {".git", "node_modules", ".venv"}
        if (project / "ProjectSettings/ProjectVersion.txt").is_file():
            result.extend(project / name for name in ("Library", "Temp"))
            omit.update(("Library", "Temp"))
        if any(name.endswith(".uproject") for name in files):
            result.extend(project / name for name in ("DerivedDataCache", "Intermediate"))
            omit.update(("DerivedDataCache", "Intermediate"))
        dirs[:] = [name for name in dirs if name not in omit
                   and not (project / name).is_symlink()
                   and (project / name).stat().st_dev == device]
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG)
    actions = parser.add_subparsers(dest="action", required=True)
    setup = actions.add_parser("configure", help="prepare the private R2 config from an Ansible payload")
    setup.add_argument("--check", action="store_true", help="preview only; write no files")
    setup.add_argument("--sops-file", type=Path, default=DEFAULT_SOPS)
    for name in ("init", "backup", "snapshots", "check", "restore-test"):
        action = actions.add_parser(name)
        action.add_argument("target", choices=("r2", "truenas"))
        if name == "init":
            action.add_argument("--apply", action="store_true")
        if name == "backup":
            action.add_argument("--run", action="store_true", help="save a real backup; default is dry-run")
        if name == "restore-test":
            action.add_argument("project", help="project folder relative to the Projects drive")
    args = parser.parse_args()
    if os.geteuid() == 0:
        parser.exit(1, "Run Restic as the workstation user, not with sudo.\n")
    os.umask(0o077)
    try:
        config_file = absolute(args.config)
        if args.action == "configure":
            configure(config_file, args.check, args.sops_file)
            return 0
        config = json.loads(read_private(config_file))
        source = absolute(config.get("source", str(Path.home() / "Projects")))
        if source == Path("/") or source.resolve() != source:
            raise ValueError("Provide a dedicated, non-symlinked Projects path")
        outside(config_file, source, "backup configuration")
        repo, password, options, env = target_settings(config, args.target, source)
        if args.action == "init" and not args.apply:
            print(f"Ready to initialize the {args.target} Restic target; add --apply to proceed.")
            return 0
        restic = shutil.which("restic")
        if not restic:
            raise ValueError("Restic is not installed; apply the workstation playbook first")
        cmd = [restic, "--repo", repo, "--password-file", str(password), *options]
        host = config.get("host", socket.gethostname())

        def run(*flags, capture=False):
            return subprocess.run([*cmd, *flags], env=env, capture_output=capture, text=True, check=True)

        if args.action == "init":
            run("init")
        elif args.action == "backup":
            if not source.is_mount():
                raise ValueError("Projects drive is not mounted; refusing to back up the fallback directory")
            if not any(source.iterdir()):
                raise ValueError("Projects mount is empty; refusing to take an empty snapshot")
            exclude = exclusions(source)
            if any(re.search(r"[\*\?\[\]\\\n]", str(path)) for path in exclude):
                raise ValueError("A cache directory has special glob characters; review excludes first")
            backup = ["backup", "--one-file-system", "--tag", TAG, "--host", host]
            if not args.run:
                backup += ["--dry-run"]
            backup += ["--exclude", ".decrypted~*.sops.*"]
            for path in exclude:
                backup += ["--exclude", str(path)]
            run(*backup, "--", str(source))
        elif args.action == "check":
            run("check")
        else:
            match = ("--tag", TAG, "--host", host, "--path", str(source))
            if args.action == "snapshots":
                run("snapshots", *match)
                return 0
            project = PurePosixPath(args.project)
            if project.is_absolute() or not project.parts or ".." in project.parts or ":" in args.project:
                raise ValueError("Specify one project relative to the Projects drive")
            snapshots = json.loads(run("snapshots", "--json", "--latest", "1", *match, capture=True).stdout)
            if len(snapshots) != 1 or not re.fullmatch(r"[0-9a-f]{64}", snapshots[0]["id"]):
                raise ValueError("No unique matching Projects snapshot; take a backup first")
            restore_base = outside(config.get("restore_directory",
                                              str(Path.home() / ".local/state/sinless-workstation/restore-tests")),
                                   source, "scratch restore directory")
            if restore_base.resolve() != restore_base:
                raise ValueError("Refusing a symlinked scratch restore directory")
            restore_base.mkdir(mode=0o700, parents=True, exist_ok=True)
            if restore_base.stat().st_uid != os.getuid() or restore_base.stat().st_mode & 0o077:
                raise ValueError("The scratch restore directory must be private and owned by your account")
            scratch = tempfile.mkdtemp(prefix="project-", dir=restore_base)
            snap_path = f"{snapshots[0]['id']}:{source / project}"
            print(f"Scratch restore destination: {scratch}", flush=True)
            run("restore", snap_path, "--verify", "--target", scratch)
            if not any(Path(scratch).iterdir()):
                raise ValueError("Restored project is empty; verify the project path in the snapshot")
            print("Verified restored files. Open this copy to finish the restore test.")
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as exc:
        if isinstance(exc, subprocess.CalledProcessError):
            if exc.stderr:
                print(exc.stderr.strip())
            parser.exit(1, f"Restic failed with exit status {exc.returncode}; no follow-up was run.\n")
        parser.exit(1, f"Backup setup: {exc}\n")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
