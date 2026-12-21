#!/usr/bin/env python3
"""Run the pinned secret scanner without exposing detected values."""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import platform
import re
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

VERSION = "8.30.1"
ASSETS = {
    "x86_64": ("x64", "551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb"),
    "aarch64": ("arm64", "e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080"),
}
MAX_ARCHIVE = 32 * 1024 * 1024


def get_binary(work):
    if sys.platform != "linux" or platform.machine() not in ASSETS:
        raise ValueError("The pinned scanner supports Linux x86_64 and arm64.")
    arch, expected = ASSETS[platform.machine()]
    name = f"gitleaks_{VERSION}_linux_{arch}.tar.gz"
    cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache")
    cache = cache / "infrastructure-secret-scan" / VERSION
    cache.mkdir(mode=0o700, parents=True, exist_ok=True)
    archive = cache / name
    if archive.is_file():
        with archive.open("rb") as cached:
            payload = cached.read(MAX_ARCHIVE + 1)
    else:
        url = f"https://github.com/gitleaks/gitleaks/releases/download/v{VERSION}/{name}"
        with urllib.request.urlopen(url, timeout=30) as response:
            if not response.geturl().startswith("https://"):
                raise ValueError("The scanner download did not remain on HTTPS.")
            payload = response.read(MAX_ARCHIVE + 1)
    if len(payload) > MAX_ARCHIVE or hashlib.sha256(payload).hexdigest() != expected:
        raise ValueError(f"Invalid scanner archive; remove {archive} and retry.")
    if not archive.exists():
        with tempfile.NamedTemporaryFile(dir=cache, delete=False) as output:
            staged = Path(output.name)
            try:
                output.write(payload)
                output.flush()
                os.replace(staged, archive)
            finally:
                staged.unlink(missing_ok=True)
    binary = work / "gitleaks"
    with tarfile.open(fileobj=io.BytesIO(payload), mode="r:gz") as bundle:
        member = bundle.getmember("gitleaks")
        if not member.isfile():
            raise ValueError("Unexpected scanner archive entry.")
        with bundle.extractfile(member) as src:
            binary.write_bytes(src.read())
    binary.chmod(0o700)
    return binary


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root)


CA_SOPS_PATH = Path("Ansible/group_vars/all/ssh/.ssh-ca-passphrases.sops.json")
SOPS_VALUE = r"ENC\[AES256_GCM,data:[A-Za-z0-9+/=]+,iv:[A-Za-z0-9+/=]+,tag:[A-Za-z0-9+/=]+,type:[a-z]+\]"


TF_SOPS_PATH = Path("Terraform/tfvars.sops.yaml")


def verify_terraform_sops_yaml(payload):
    """Accept the flat YAML shape emitted by SOPS, never plaintext scalars."""
    try:
        data = payload.decode("utf-8")
        top, metadata = data.split("\nsops:\n", 1)
        lines = top.splitlines()
        names = set()
        for line in lines:
            entry = re.fullmatch(r"([A-Z][A-Z0-9_]*|TF_VAR_[a-z_]+): (" + SOPS_VALUE + r")", line)
            if not entry or entry[1] in names:
                raise ValueError
            names.add(entry[1])
        if not names or not re.search(r"(?m)^    mac: " + SOPS_VALUE + r"$", metadata):
            raise ValueError
        shape = (
            r"    age:\n"
            r"(?:        - enc: \|\n"
            r"            -----BEGIN AGE ENCRYPTED FILE-----\n"
            r"(?:            [A-Za-z0-9+/=]+\n)+"
            r"            -----END AGE ENCRYPTED FILE-----\n"
            r"          recipient: age1[a-z0-9]{58}\n)+"
            r'    lastmodified: "[0-9TZ:+.-]+"\n'
            r"    mac: " + SOPS_VALUE + r"\n"
            r"    unencrypted_suffix: _unencrypted\n"
            r"    version: [0-9]+(?:\.[0-9]+)+\n?"
        )
        if not re.fullmatch(shape, metadata):
            raise ValueError
    except (UnicodeError, ValueError):
        raise ValueError("Expected fully encrypted SOPS YAML: Terraform/tfvars.sops.yaml") from None


def verify_sops_blob(path, payload):
    """A filename alone does not make plaintext safe to commit."""
    if path == TF_SOPS_PATH:
        verify_terraform_sops_yaml(payload)
        return
    if path != CA_SOPS_PATH and not (".secrets" in path.parts and path.name.endswith(".sops.json")):
        return
    def unique(pairs):
        result = {}
        for key, item in pairs:
            if key in result:
                raise ValueError("Duplicate JSON key.")
            result[key] = item
        return result

    def sealed(value):
        if isinstance(value, dict):
            return all(sealed(v) for v in value.values())
        if isinstance(value, list):
            return all(sealed(v) for v in value)
        return isinstance(value, str) and re.fullmatch(SOPS_VALUE, value) is not None

    try:
        envelope = json.loads(payload, object_pairs_hook=unique)
        metadata = envelope.pop("sops")
        if (not envelope or not sealed(envelope)
                or not re.fullmatch(SOPS_VALUE, metadata["mac"])
                or not isinstance(metadata["version"], str)):
            raise ValueError("Unencrypted payload.")
        if path == CA_SOPS_PATH and (set(envelope) != {"host", "user"}
                                     or not all(isinstance(v, str) for v in envelope.values())):
            raise ValueError("Invalid CA passphrase record.")
    except (AttributeError, KeyError, TypeError, UnicodeError, ValueError):
        raise ValueError(f"Expected fully encrypted SOPS JSON: {str(path)!r}") from None


def verify_sops_history(root, revision):
    for rev in git(root, "rev-list", *revision.split()).decode("ascii").split():
        changed = git(root, "diff-tree", "--root", "-m", "--no-commit-id", "-r",
                      "--name-only", "--diff-filter=ACMRT", "-z", rev, "--",
                      ":(glob)**/.secrets/**/*.sops.json", str(CA_SOPS_PATH), str(TF_SOPS_PATH))
        for name in set(changed.split(b"\0")) - {b""}:
            path = Path(os.fsdecode(name))
            blob = f"{rev}:{path}"
            if git(root, "cat-file", "-t", blob).strip() == b"blob":
                verify_sops_blob(path, git(root, "cat-file", "blob", blob))


def snapshot(root, target, staged):
    target.mkdir(mode=0o700)
    if staged:
        paths = git(root, "diff", "--cached", "--name-only", "--diff-filter=ACMRT",
                    "--no-renames", "-z", "--")
    else:
        paths = git(root, "ls-tree", "-rz", "--name-only", "HEAD")
    for value in paths.split(b"\0"):
        if not value:
            continue
        name = os.fsdecode(value)
        path = Path(name)
        if path.is_absolute() or ".." in path.parts:
            raise ValueError("Unexpected pathname in Git.")
        rev = f":{name}" if staged else f"HEAD:{name}"
        # Submodules are commit references, not file content in this repository.
        if git(root, "cat-file", "-t", rev).strip() != b"blob":
            continue
        if path in {CA_SOPS_PATH, TF_SOPS_PATH} or (".secrets" in path.parts and path.name.endswith(".sops.json")):
            verify_sops_blob(path, git(root, "cat-file", "blob", rev))
        dest = target / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        with dest.open("xb") as out:
            subprocess.run(["git", "cat-file", "blob", rev], cwd=root, stdout=out, check=True)
    return any(target.iterdir())



def history_range(root):
    event_name = os.environ.get("GITHUB_EVENT_NAME")
    event_path = os.environ.get("GITHUB_EVENT_PATH")
    if event_path and event_name in {"push", "pull_request"}:
        event = json.loads(Path(event_path).read_text())
        before = (event.get("before") if event_name == "push"
                  else event["pull_request"]["base"]["sha"])
        if not isinstance(before, str) or re.fullmatch(r"[a-f0-9]{40}", before) is None:
            raise ValueError("Missing or invalid CI base commit.")
        if before == "0" * 40:
            base = subprocess.run(["git", "merge-base", "HEAD", "refs/remotes/origin/main"],
                                  cwd=root, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            if base.returncode != 0:
                return "HEAD"
            before = base.stdout.decode("ascii").strip()
            if before == git(root, "rev-parse", "HEAD").decode("ascii").strip():
                return "--max-count=1 HEAD"
        git(root, "cat-file", "-e", before + "^{commit}")
        return f"{before}..HEAD"
    return "--max-count=1 HEAD"


def scan(binary_args, args, root, report):
    report.unlink(missing_ok=True)
    status = subprocess.run([*binary_args, "--report-format", "json",
                             "--report-path", str(report), *args], cwd=root).returncode
    if status == 17 and report.is_file():
        # Never emit the finding line, match, or secret text.
        for finding in json.loads(report.read_text())[:50]:
            name = finding["File"]
            print(f"Secret finding: {json.dumps(name)}:{finding['StartLine']} "
                  f"({json.dumps(finding['RuleID'])})", file=sys.stderr)
    return status


def run():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["staged", "ci", "history"])
    args = parser.parse_args()
    root = Path(os.fsdecode(git(None, "rev-parse", "--show-toplevel").rstrip(b"\n")))
    policy = Path(__file__).resolve().parent / "gitleaks.toml"
    with tempfile.TemporaryDirectory(prefix="infra-secret-scan-") as directory:
        work = Path(directory)
        files = work / "snapshot"
        if args.mode != "history" and not snapshot(root, files, args.mode == "staged"):
            print("No files to check.")
            if args.mode == "staged":
                return 0
        binary = get_binary(work)
        base = [str(binary), "--config", str(policy), "--redact=100", "--no-banner",
                "--exit-code", "17", "--gitleaks-ignore-path", str(work)]
        report = work / "findings.json"
        if files.is_dir() and any(files.iterdir()):
            status = scan(base, ["dir", str(files)], root, report)
            if status:
                return status
        if args.mode in {"ci", "history"}:
            if git(root, "rev-parse", "--is-shallow-repository").strip() != b"false":
                raise ValueError("History secret scanning requires a full checkout.")
            revision = "HEAD" if args.mode == "history" else history_range(root)
            if args.mode == "ci":
                verify_sops_history(root, revision)
            return scan(base, ["git", "--log-opts=" + revision, str(root)], root, report)
        return 0


if __name__ == "__main__":
    try:
        sys.exit(run())
    except (OSError, ValueError, KeyError, tarfile.TarError, subprocess.CalledProcessError) as error:
        print(f"Secret scan could not complete: {error}", file=sys.stderr)
        sys.exit(2)
