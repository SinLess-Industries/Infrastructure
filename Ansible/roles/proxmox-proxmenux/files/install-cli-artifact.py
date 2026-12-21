#!/usr/bin/env python3
"""Check and install reviewed, relocatable CLI-only artifacts without executing them."""
import argparse
import hashlib
from pathlib import Path, PurePosixPath
import re
import shutil
import tarfile
import tempfile

MAX_ARCHIVE = 32 * 1024 * 1024
MAX_FILES = 5000
MAX_PAYLOAD = 64 * 1024 * 1024
ENTRY = "bin/proxmenux-menu"
SAFE_PATH = re.compile(r"(?:bin(?:/proxmenux-menu)?|share(?:/[A-Za-z0-9_-][A-Za-z0-9_.-]*)*)\Z")


def inspect(archive):
    """Reject unbounded archives, links, special files, or non-CLI layouts."""
    seen = {}
    total = 0
    for item in archive:
        path = PurePosixPath(item.name)
        if not SAFE_PATH.fullmatch(str(path)) or ".." in path.parts:
            raise ValueError(f"unexpected archive path: {item.name!r}")
        if len(item.name) > 240 or str(path) in seen or len(seen) >= MAX_FILES:
            raise ValueError("too many entries, duplicate entries or an overlong path")
        if not (item.isdir() or item.isfile()) or item.size < 0:
            raise ValueError("links and special archive entries are prohibited")
        if (str(path) in {"bin", "share"} and not item.isdir()) or (
            str(path) == ENTRY and (not item.isfile() or not item.mode & 0o111)
        ):
            raise ValueError("invalid directory or non-executable CLI entrypoint")
        total += item.size
        if total > MAX_PAYLOAD:
            raise ValueError("archive exceeds the allowed unpacked size")
        seen[str(path)] = item
    if ENTRY not in seen:
        raise ValueError("archive lacks bin/proxmenux-menu")
    for path in seen:
        for parent in PurePosixPath(path).parents:
            if str(parent) in seen and not seen[str(parent)].isdir():
                raise ValueError("an archive file shadows a directory")
    return seen


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--archive", required=True, type=Path)
    parser.add_argument("--sha256", required=True)
    parser.add_argument("--verify-only", action="store_true")
    parser.add_argument("--release", type=Path)
    args = parser.parse_args()
    if not re.fullmatch(r"[0-9a-f]{64}", args.sha256):
        parser.error("an exact SHA-256 is required")
    if args.verify_only == bool(args.release):
        parser.error("select exactly one of --verify-only or --release")
    try:
        if args.archive.is_symlink() or not args.archive.is_file() or (
            args.archive.stat().st_size > MAX_ARCHIVE
        ):
            raise ValueError("archive must be a bounded regular file")
        with args.archive.open("rb") as raw:
            if hashlib.file_digest(raw, "sha256").hexdigest() != args.sha256:
                raise ValueError("archive did not match the approved SHA-256")
            raw.seek(0)
            with tarfile.open(fileobj=raw, mode="r:gz") as archive:
                records = inspect(archive)
                if args.verify_only:
                    print("verified")
                    return
                release = args.release
                if release.is_symlink():
                    raise ValueError("release must not be a symlink")
                if release.exists():
                    entry = release / ENTRY
                    marker = release / ".artifact-sha256"
                    if (
                        entry.is_file() and not entry.is_symlink()
                        and marker.is_file() and not marker.is_symlink()
                        and marker.read_text().strip() == args.sha256
                    ):
                        print("already present")
                        return
                    raise ValueError("release directory exists without a matching verified marker")
                with tempfile.TemporaryDirectory(prefix=".proxmox-cli-", dir=release.parent) as td:
                    staging = Path(td)
                    for name, item in records.items():
                        target = staging / name
                        if item.isdir():
                            target.mkdir(parents=True, exist_ok=True)
                            continue
                        target.parent.mkdir(parents=True, exist_ok=True)
                        with archive.extractfile(item) as src, target.open("xb") as output:
                            shutil.copyfileobj(src, output)
                        target.chmod(0o755 if item.mode & 0o111 else 0o644)
                    marker = staging / ".artifact-sha256"
                    marker.write_text(args.sha256 + "\n")
                    marker.chmod(0o644)
                    staging.chmod(0o755)
                    staging.rename(release)
                print("installed")
    except (OSError, tarfile.TarError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
