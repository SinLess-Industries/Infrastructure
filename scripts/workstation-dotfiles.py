#!/usr/bin/env python3
"""Capture and restore a pinned snapshot of the workstation-managed dotfiles."""

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import tempfile

BASE_FILES = {".zshenv", ".zshrc", ".zsh_aliases"}
PROMPT_FILE = ".zsh_prompt"
STARSHIP = re.compile(r"\.config/[A-Za-z0-9_-]+\.toml\Z")
SNAP_ID = re.compile(r"[0-9a-f]{24}\Z")
MAX_FILE_BYTES = 2 * 1024 * 1024
MAX_SNAPSHOT_BYTES = 16 * 1024 * 1024


def checked_parent(path):
    if path.parent.resolve() != path.parent:
        raise ValueError(f"Refusing a symlinked parent: {path.parent}")


def read_regular(path, limit):
    checked_parent(path)
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        return None
    with os.fdopen(fd, "rb") as stream:
        attrs = os.fstat(stream.fileno())
        if not stat.S_ISREG(attrs.st_mode) or attrs.st_uid != os.getuid():
            raise ValueError(f"Not a regular file owned by this user: {path}")
        contents = stream.read(limit + 1)
        if len(contents) > limit:
            raise ValueError(f"File exceeds snapshot limit: {path}")
        return contents, attrs.st_mode & 0o777


def atomic_write(path, contents, mode):
    checked_parent(path)
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    checked_parent(path)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as stream:
        temp = Path(stream.name)
        try:
            stream.write(contents)
            stream.flush()
            os.fchmod(stream.fileno(), mode)
            os.fsync(stream.fileno())
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def snapshot_dir(home, create=False):
    directory = home / ".local/state/sinless-workstation/dotfiles"
    if directory.resolve() != directory:
        raise ValueError("Refusing a symlinked snapshot directory")
    if create:
        directory.mkdir(parents=True, exist_ok=True, mode=0o700)
    attrs = directory.stat() if directory.exists() else None
    if attrs and (not stat.S_ISDIR(attrs.st_mode) or attrs.st_uid != os.getuid()
                  or attrs.st_mode & 0o077):
        raise ValueError("Snapshot storage must be a private directory owned by this user")
    return directory


def allowed_paths(paths):
    names = set(paths)
    extras = names - BASE_FILES - {PROMPT_FILE}
    return BASE_FILES <= names and len(extras) <= 1 and all(STARSHIP.fullmatch(n) for n in extras)


def read_state(home, names):
    entries = {}
    for name in sorted(names):
        data = read_regular(home / name, MAX_FILE_BYTES)
        entries[name] = None if data is None else {
            "mode": data[1], "contents": base64.b64encode(data[0]).decode("ascii")
        }
    return entries


def snapshot_bytes(entries):
    return json.dumps({"format": 1, "files": entries}, sort_keys=True).encode("utf-8") + b"\n"


def snap_id(data):
    return hashlib.sha256(data).hexdigest()[:24]


def save(home, entries):
    data = snapshot_bytes(entries)
    ident = snap_id(data)
    path = snapshot_dir(home, create=True) / (ident + ".json")
    previous = read_regular(path, MAX_SNAPSHOT_BYTES)
    if previous is None:
        atomic_write(path, data, 0o600)
        return ident, True
    if previous != (data, 0o600):
        raise ValueError(f"Existing snapshot {ident} failed verification")
    return ident, False


def load(home, ident):
    if not SNAP_ID.fullmatch(ident):
        raise ValueError("Invalid snapshot ID; run the list command")
    data = read_regular(snapshot_dir(home) / (ident + ".json"), MAX_SNAPSHOT_BYTES)
    if data is None or data[1] != 0o600 or snap_id(data[0]) != ident:
        raise ValueError(f"Snapshot {ident} missing or failed integrity verification")
    manifest = json.loads(data[0])
    if not isinstance(manifest, dict) or manifest.get("format") != 1:
        raise ValueError("Invalid snapshot format")
    entries = manifest.get("files")
    if not isinstance(entries, dict) or not allowed_paths(entries):
        raise ValueError("Snapshot contains unexpected paths")
    for entry in entries.values():
        if entry is None:
            continue
        if (not isinstance(entry, dict) or set(entry) != {"mode", "contents"}
                or type(entry["mode"]) is not int or not 0 <= entry["mode"] <= 0o777
                or not isinstance(entry["contents"], str)
                or len(base64.b64decode(entry["contents"], validate=True)) > MAX_FILE_BYTES):
            raise ValueError("Invalid snapshot file entry")
    return entries


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    subparsers = parser.add_subparsers(dest="action", required=True)
    capture = subparsers.add_parser("snapshot")
    capture.add_argument("--starship-file", default=".config/starship.toml")
    capture.add_argument("--native-prompt", action="store_true")
    subparsers.add_parser("list")
    restore = subparsers.add_parser("restore")
    restore.add_argument("id")
    restore.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    if os.geteuid() == 0:
        parser.exit(1, "Run as the workstation user, without sudo.\n")
    os.umask(0o077)
    home = Path.home().resolve()
    try:
        if args.action == "snapshot":
            names = set(BASE_FILES)
            if args.native_prompt:
                names.add(PROMPT_FILE)
            if args.starship_file:
                if not STARSHIP.fullmatch(args.starship_file):
                    raise ValueError("Starship file must be a TOML file directly under .config")
                names.add(args.starship_file)
            ident, created = save(home, read_state(home, names))
            print(f"{'Created' if created else 'Reused'} snapshot {ident}")
        elif args.action == "list":
            directory = snapshot_dir(home)
            paths = sorted(
                (p for p in directory.glob("*.json") if SNAP_ID.fullmatch(p.stem)),
                key=lambda p: p.lstat().st_mtime, reverse=True,
            )
            print("\n".join(p.stem for p in paths) if paths else "No dotfile snapshots yet.")
        else:
            desired = load(home, args.id)
            current = read_state(home, desired)
            changes = [n for n in sorted(desired) if desired[n] != current[n]]
            for name in changes:
                print(f"{'Remove' if desired[name] is None else 'Restore'} {name}")
            if not changes:
                print("No changes needed.")
            elif not args.apply:
                print("Preview only. Add --apply to restore this snapshot.")
            else:
                safety_id, _ = save(home, current)
                print(f"Current state saved as {safety_id}", flush=True)
                for name in changes:
                    path = home / name
                    if read_state(home, [name])[name] != current[name]:
                        raise ValueError(f"File changed during restore: {name}; safety snapshot kept")
                    entry = desired[name]
                    if entry is None:
                        path.unlink()
                    else:
                        atomic_write(path, base64.b64decode(entry["contents"], validate=True), entry["mode"])
                print(f"Restored snapshot {args.id}")
    except (OSError, ValueError) as exc:
        parser.exit(1, f"Dotfile rollback: {exc}\n")


if __name__ == "__main__":
    main()
