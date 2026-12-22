#!/usr/bin/env python3
"""Download, verify, and install vendor game editors for the current user."""

import argparse
import hashlib
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import sys
import tarfile
import tempfile
import zipfile
from urllib import error, parse, request

EDITORS = {
    "unreal": ("Unreal Engine", "Engine/Binaries/Linux/UnrealEditor", "UE", "#23232e"),
    "unity": ("Unity Editor", "Editor/Unity", "U", "#283a56"),
}


def inside(root, path):
    if not path.resolve().is_relative_to(root):
        raise ValueError(f"Path leaves its installation directory: {path.name}")
    return path


def write_atomic(path, content):
    if path.is_file() and not path.is_symlink() and path.read_bytes() == content:
        return False
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as dest:
        temp = Path(dest.name)
        try:
            dest.write(content)
            dest.flush()
            os.fchmod(dest.fileno(), 0o644)
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)
    return True


def extract_zip(archive, stage):
    # Write regular files first, then create only in-tree links. Never follow
    # an archive-supplied link while writing a member.
    links = []
    with zipfile.ZipFile(archive) as bundle:
        for info in bundle.infolist():
            member = PurePosixPath(info.filename)
            if member.is_absolute() or ".." in member.parts or "\\" in info.filename:
                raise ValueError(f"Unsafe ZIP member: {info.filename}")
            dest = inside(stage, stage.joinpath(*member.parts))
            mode = info.external_attr >> 16
            if info.is_dir():
                dest.mkdir(parents=True, exist_ok=True)
                continue
            dest.parent.mkdir(parents=True, exist_ok=True)
            if stat.S_ISLNK(mode):
                if info.file_size > 4096:
                    raise ValueError("ZIP symlink target is too long")
                target = bundle.read(info).decode("utf-8")
                if Path(target).is_absolute() or "\\" in target:
                    raise ValueError("ZIP symlink has an absolute or non-POSIX target")
                inside(stage, dest.parent / target)
                links.append((dest, target))
            else:
                if stat.S_IFMT(mode) not in (0, stat.S_IFREG):
                    raise ValueError("ZIP member is not a regular file")
                with bundle.open(info) as src, dest.open("xb") as out:
                    shutil.copyfileobj(src, out)
                if mode & 0o111:
                    dest.chmod(0o755)
    for dest, target in links:
        inside(stage, dest.parent / target)
        dest.symlink_to(target)
    for dest, _ in links:
        inside(stage, dest)


UNITY_HOSTS = {"download.unity3d.com", "download.unity.com"}
EPIC_SUFFIXES = (".epicgames.com", ".unrealengine.com")


def trusted_url(engine, url):
    try:
        parts = parse.urlsplit(url)
        host = parts.hostname or ""
        allowed = host in UNITY_HOSTS if engine == "unity" else (
            host in {"epicgames.com", "unrealengine.com", "epicgames-download1.akamaized.net"}
            or host.endswith(EPIC_SUFFIXES)
        )
        if (parts.scheme != "https" or not allowed or parts.port not in (None, 443)
                or parts.username or parts.password or parts.fragment):
            raise ValueError
    except ValueError:
        raise ValueError("Download must use an HTTPS URL on the editor vendor's download service") from None


def fetch(engine, url, output, size):
    trusted_url(engine, url)

    class VendorRedirects(request.HTTPRedirectHandler):
        def redirect_request(self, req, fp, code, msg, headers, newurl):
            trusted_url(engine, newurl)
            return super().redirect_request(req, fp, code, msg, headers, newurl)

    if size and shutil.disk_usage(output.parent).free <= size:
        raise ValueError("Not enough disk space to download the editor archive")
    opening = request.build_opener(VendorRedirects())
    maximum = size or 100 * 1024 ** 3
    count = 0
    try:
        with opening.open(url, timeout=90) as response, output.open("xb") as dest:
            while chunk := response.read(1024 * 1024):
                count += len(chunk)
                if count > maximum:
                    raise ValueError("Editor archive exceeds the expected download size")
                dest.write(chunk)
    except error.HTTPError as exc:
        raise ValueError(f"Vendor download returned HTTP {exc.code}; check the URL or Epic access") from None
    except (error.URLError, TimeoutError):
        raise ValueError("Vendor download connection failed or timed out") from None
    if not count or (size and count != size):
        raise ValueError("Editor archive size does not match")
    return output


def extract_verified(args, archive, stage, digest, algorithm, executable):
    with archive.open("rb") as bundle:
        if args.bytes and os.fstat(bundle.fileno()).st_size != args.bytes:
            raise ValueError("Editor archive size does not match")
        if hashlib.file_digest(bundle, algorithm).hexdigest() != digest:
            raise ValueError(f"Editor archive {algorithm.upper()} does not match")
        bundle.seek(0)
        if args.engine == "unreal":
            extract_zip(bundle, stage)
        else:
            with tarfile.open(fileobj=bundle, mode="r:xz") as tar:
                tar.extractall(stage, filter="data")
    candidate = inside(stage, stage / executable)
    if not candidate.is_file() or not os.access(candidate, os.X_OK):
        raise ValueError(f"Archive does not contain executable {executable}")


def install(args):
    home = Path.home().resolve()
    name, executable, mark, color = EDITORS[args.engine]
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}", args.version):
        raise ValueError("Invalid editor version label")
    digest = (args.sha256 or args.vendor_md5).lower()
    algorithm = "sha256" if args.sha256 else "md5"
    if algorithm == "sha256":
        if not re.fullmatch(r"[0-9a-f]{64}", digest):
            raise ValueError("Provide the archive SHA-256")
    elif (args.engine != "unity" or not args.download or args.bytes <= 0
          or not re.fullmatch(r"[0-9a-f]{32}", digest)):
        raise ValueError("Vendor MD5 requires a size-pinned Unity download; use SHA-256 otherwise")
    if args.bytes < 0:
        raise ValueError("Archive size must be non-negative")
    if not re.fullmatch(r"/[A-Za-z0-9_/ .-]+", str(home)):
        raise ValueError("Home path cannot be represented safely in a desktop launcher")
    root = inside(home, home / ".local/opt/sinless-game-dev")
    root.mkdir(parents=True, exist_ok=True)
    dest = root / f"{args.engine}-{args.version}-{digest[:12]}"
    editor = dest / executable
    marker = dest / f".archive-{algorithm}"
    if dest.exists() or dest.is_symlink():
        inside(root.resolve(), dest)
        if dest.is_symlink() or not marker.is_file() or marker.read_text().strip() != digest:
            raise ValueError("Existing editor directory is not the expected managed installation")
    else:
        with tempfile.TemporaryDirectory(dir=root, prefix=".editor-") as scratch:
            stage = Path(scratch) / "install"
            stage.mkdir()
            if args.download:
                url = sys.stdin.readline(16384).strip()
                archive = fetch(args.engine, url, Path(scratch) / "vendor-download", args.bytes)
            else:
                archive = Path(args.archive).expanduser()
                if not archive.is_absolute() or not archive.is_file():
                    raise ValueError("Provide an absolute path to an official local editor archive")
            extract_verified(args, archive, stage, digest, algorithm, executable)
            (stage / marker.name).write_text(digest + "\n")
            stage.rename(dest)
        print(f"Installed {name} {args.version}")
    inside(dest, editor)
    if not editor.is_file() or not os.access(editor, os.X_OK):
        raise ValueError("Installed editor executable is missing or not executable")
    data = Path(os.environ.get("XDG_DATA_HOME") or home / ".local/share")
    if not data.is_absolute():
        raise ValueError("XDG_DATA_HOME must be an absolute path")
    data = inside(home, data)
    if not re.fullmatch(r"/[A-Za-z0-9_/ .-]+", str(data)):
        raise ValueError("XDG_DATA_HOME cannot be represented safely in a desktop launcher")
    apps = inside(home, data / "applications")
    icons = inside(home, data / "icons/hicolor/scalable/apps")
    for directory in (apps, icons):
        directory.mkdir(parents=True, exist_ok=True)
    app_id = f"sinless-game-dev-{args.engine}"
    icon = icons / f"{app_id}.svg"
    icon_text = (
        '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">'
        f'<rect x="8" y="8" width="112" height="112" rx="23" fill="{color}"/>'
        '<text x="64" y="83" text-anchor="middle" font-family="sans-serif" '
        f'font-size="54" font-weight="700" fill="#ffffff">{mark}</text></svg>\n'
    )
    launcher = (
        f'[Desktop Entry]\nType=Application\nName={name}\nComment=Launch {name} {args.version}\n'
        f'Exec="{editor}"\nPath={editor.parent}\nIcon={icon}\n'
        'Terminal=false\nCategories=Development;\n'
    )
    changed = write_atomic(icon, icon_text.encode())
    changed = write_atomic(apps / f"{app_id}.desktop", launcher.encode()) or changed
    print(f"{'Updated launcher' if changed else 'Launcher ready'}: {name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", choices=EDITORS)
    parser.add_argument("--version", required=True)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--archive")
    source.add_argument("--download", action="store_true", help="read the vendor URL on stdin")
    checksum = parser.add_mutually_exclusive_group(required=True)
    checksum.add_argument("--sha256")
    checksum.add_argument("--vendor-md5")
    parser.add_argument("--bytes", type=int, default=0)
    if os.geteuid() == 0:
        parser.exit(1, "Run as the desktop user, not root.\n")
    try:
        install(parser.parse_args())
    except (OSError, ValueError, RuntimeError, tarfile.TarError, zipfile.BadZipFile) as exc:
        parser.exit(1, f"Game editor installation stopped: {exc}\n")


if __name__ == "__main__":
    main()
