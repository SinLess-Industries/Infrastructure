import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
managed = root / "kubernetes/namespaces/flux-system/secrets/managed"
private = managed.parent
for p in private.iterdir():
    if p.is_symlink():
        raise SystemExit(f"Unexpected symlink: {p}")
    if p.is_file():
        p.unlink()
    elif p != managed:
        raise SystemExit(f"Unexpected subdirectory: {p}")
encrypted = re.compile(r"\.sops\.(yaml|yml|json)$")
kind_secret = re.compile(r"(?m)^\s*kind:\s*['\"]?Secret(?:['\"]?\s*(?:#.*)?$)")
for p in root.rglob("*"):
    if p.is_symlink():
        raise SystemExit(f"Unexpected symlink: {p}")
    if not p.is_file():
        continue
    if encrypted.search(p.name):
        if p.parent != managed:
            p.unlink()
            continue
        s = p.read_text()
        header = re.search(r"(?m)^data:\n((?:  [^\n]+\n)+)", s)
        if (p.suffix != ".yaml" or len(kind_secret.findall(s)) != 1 or
                re.search(r"(?m)^---\s*$|^stringData:", s) or not header or
                not all(re.fullmatch(r" +[A-Za-z0-9_.-]+: ENC\[AES256_GCM,.*\]", line)
                        for line in header[1].splitlines()) or
                not re.search(r"(?m)^sops:\n", s)):
            raise SystemExit(f"Invalid encrypted Secret: {p}")
    elif p.suffix in {".yaml", ".yml", ".json"} and (
            kind_secret.search(p.read_text()) or
            re.search(r'"kind"\s*:\s*"Secret"', p.read_text())):
        raise SystemExit(f"Unencrypted Secret is not allowed in the bundle: {p}")
