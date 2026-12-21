#!/usr/bin/python3
"""Stage an official stable Desktop Commander release; restart and verify or roll back."""
import argparse, fcntl, json, os, re, shutil, stat, subprocess, sys, tempfile, time
from pathlib import Path
from urllib.parse import urlsplit

UNIT = "desktop-commander.service"
NODE = "/usr/local/bin/node"
PACKAGE = "@wonderwhy-er/desktop-commander"
REL = Path("node_modules") / PACKAGE
ENTRY = REL / "dist/index.js"
STATE = Path("/var/lib/desktop-commander-updater")
DROP = Path("/etc/systemd/system/desktop-commander.service.d/60-managed-release.conf")
REGISTRY = "https://registry.npmjs.org/"
SEM = r"(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)"
CUR = re.compile(r"(/opt/desktop-commander(?:/" + SEM + r")?|/var/lib/desktop-commander-updater/releases/" + SEM + r")/" + re.escape(str(ENTRY)) + r" remote(?:\s|;)")
SUCCESS = re.compile(r"Device ready|Desktop Commander Remote is connected|Connected to relay|Connection established", re.I)
SRI = re.compile(r"sha512-[A-Za-z0-9+/]+={0,2}")
ENV = {**os.environ, "PATH": "/usr/local/bin:/usr/bin:/bin", "LC_ALL": "C"}
NPM = ["/usr/local/bin/npm", "--userconfig=/etc/desktop-commander-updater/npm-user-empty",
       "--globalconfig=/etc/desktop-commander-updater/npm-global-empty",
       "--registry="+REGISTRY, "--strict-ssl=true", "--fetch-retries=1", "--fetch-timeout=15000"]


def run(*args, cwd=None, timeout=30):
    p = subprocess.run(args, cwd=cwd, env=ENV, text=True, stdin=subprocess.DEVNULL,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout)
    if p.returncode:
        raise ValueError(f"{Path(args[0]).name} {args[1]} failed (exit {p.returncode}).")
    return p.stdout


def version(value):
    if not isinstance(value, str) or not re.fullmatch(SEM, value):
        raise ValueError("Expected a stable semantic version.")
    return tuple(map(int, value.split(".")))


def package(prefix):
    meta = json.loads((prefix / REL / "package.json").read_text())
    if meta.get("name") != PACKAGE or not (prefix / ENTRY).is_file():
        raise ValueError("The expected Desktop Commander executable is missing.")
    version(meta["version"])
    return meta["version"]


def latest():
    raw = json.loads(run(*NPM, "view", PACKAGE+"@latest", "version", "dist.integrity", "--json"))
    current = raw.get("version")
    integrity = raw.get("dist.integrity")
    version(current)
    if not isinstance(integrity, str) or not SRI.fullmatch(integrity):
        raise ValueError("The official package metadata did not provide SHA-512 integrity.")
    return current, integrity


def service(*fields):
    return run("systemctl", "show", UNIT, *["-p"+field for field in fields])


def live():
    info = service("ExecStart", "User", "FragmentPath", "DropInPaths")
    found = CUR.search(info)
    if not found or "argv[]="+NODE+" " not in info or "\nUser=root\n" not in "\n"+info:
        raise ValueError("Unexpected service command or service account; refusing automatic changes.")
    paths = next((x.split("=", 1)[1].split() for x in info.splitlines() if x.startswith("DropInPaths=")),[])
    if any(Path(item) != DROP for item in paths):
        raise ValueError("Unmanaged service drop-ins must be reviewed before automated updates.")
    prefix = Path(found.group(1))
    return prefix, package(prefix)


def put(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent) as out:
        out.write(data)
        out.flush()
        os.fsync(out.fileno())
        os.link(out.name, out.name + ".ready")
        try:
            os.replace(out.name + ".ready", path)
        finally:
            Path(out.name + ".ready").unlink(missing_ok=True)


def validate_lock(path, v, integrity):
    deps = json.loads(path.read_text())["packages"]
    direct = deps.get(str(REL), {})
    if direct.get("version") != v or direct.get("integrity") != integrity:
        raise ValueError("The lockfile does not match the published release.")
    for name, item in deps.items():
        if name == "":
            continue
        url = urlsplit(item.get("resolved",""))
        if (url.scheme != "https" or url.netloc != "registry.npmjs.org"
                or not SRI.fullmatch(item.get("integrity",""))):
            raise ValueError("A dependency does not come from the verified npm registry.")


def stage(v, integrity):
    releases = STATE / "releases"
    releases.mkdir(mode=0o700, exist_ok=True)
    dest = releases / v
    if dest.exists():
        if dest.is_symlink() or package(dest) != v:
            raise ValueError("An unexpected existing staged release was found.")
        validate_lock(dest / "package-lock.json", v, integrity)
        return dest
    with tempfile.TemporaryDirectory(dir=releases, prefix=".stage-") as folder:
        tmp = Path(folder)
        (tmp / "package.json").write_text(json.dumps(
            {"name":"sinless-desktop-commander-release","private":True,"dependencies":{PACKAGE:v}}))
        run(*NPM, "install", "--package-lock-only", "--ignore-scripts", "--no-fund", "--no-audit",
            cwd=tmp, timeout=180)
        validate_lock(tmp / "package-lock.json", v, integrity)
        run(*NPM, "ci", "--ignore-scripts", "--omit=dev", "--no-audit", "--no-fund",
            cwd=tmp, timeout=270)
        if package(tmp) != v:
            raise ValueError("The staged executable is not the requested version.")
        run(NODE, "--check", str(tmp / ENTRY))
        tmp.rename(dest)
    return dest


def busy(active_entry):
    info = dict(x.split("=",1) for x in service("ControlGroup","MainPID").splitlines() if "=" in x)
    if not info.get("ControlGroup","").startswith("/"):
        raise ValueError("Cannot verify the current service process group.")
    pids = (Path("/sys/fs/cgroup") / info["ControlGroup"].lstrip("/") / "cgroup.procs").read_text().split()
    main = info["MainPID"]
    permanent_worker = False
    for pid in pids:
        if pid == main:
            continue
        try:
            proc = Path("/proc") / pid
            args = (proc / "cmdline").read_bytes().split(b"\0")
            parent = re.search(r"(?m)^PPid:\s*(\d+)$", (proc / "status").read_text())
            # Remote runs one stdio companion with exactly the same package entry.
            # Its own command/session children are not exempt.
            if (not permanent_worker and parent and parent.group(1) == main
                    and os.fsencode(active_entry) in args
                    and (proc / "exe").resolve() == Path(NODE).resolve()):
                permanent_worker = True
                continue
            return True
        except FileNotFoundError:
            continue
    return False


def reboot_service():
    run("systemctl","daemon-reload")
    run("systemctl","restart",UNIT,timeout=60)


def wait_connected(v, previous_invocation):
    deadline = time.monotonic()+65
    while time.monotonic() < deadline:
        info = dict(x.split("=",1) for x in service("InvocationID","ActiveState","MainPID").splitlines() if "=" in x)
        invocation = info.get("InvocationID","")
        if (info.get("ActiveState") == "active" and int(info.get("MainPID") or 0) > 0
                and re.fullmatch(r"[a-f0-9]{32}",invocation) and invocation != previous_invocation):
            log = run("journalctl","--no-pager","--output=cat","_SYSTEMD_INVOCATION_ID="+invocation)
            if SUCCESS.search(log) and live()[1] == v:
                return
        time.sleep(2)
    raise ValueError("The replacement service did not report a successful connection.")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check",action="store_true")
    opts = ap.parse_args()
    if os.geteuid() != 0:
        raise ValueError("Run on the intended hypervisor as root.")
    os.umask(0o077)
    old, installed = live()
    offered, integrity = latest()
    print(f"Desktop Commander installed={installed}, stable={offered}",flush=True)
    if opts.check or version(offered) <= version(installed):
        return
    STATE.mkdir(mode=0o700,exist_ok=True)
    ENV.update(HOME=str(STATE), npm_config_cache=str(STATE / ".npm"))
    with (STATE/"update.lock").open("a") as lock:
        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
        if live() != (old,installed):
            raise ValueError("The active install changed during preflight.")
        failed = STATE / ("failed-" + offered)
        if failed.exists():
            print("This release rolled back previously; waiting for a newer stable release.")
            return
        dest = stage(offered, integrity)
        if busy(old / ENTRY):
            print("Desktop Commander has active child processes; deferring update.")
            return
        run("systemctl","is-active",UNIT)
        previous = next((x.split("=",1)[1] for x in service("InvocationID").splitlines()
                         if x.startswith("InvocationID=")),"")
        DROP.parent.mkdir(mode=0o755,exist_ok=True)
        old_drop = DROP.read_bytes() if DROP.exists() else None
        drop = f"[Service]\nExecStart=\nExecStart={NODE} {dest / ENTRY} remote\n".encode()
        put(DROP,drop)
        try:
            run("systemd-analyze","verify",UNIT,timeout=40)
            reboot_service()
            wait_connected(offered,previous)
        except (OSError,ValueError,subprocess.TimeoutExpired):
            if old_drop is None:
                DROP.unlink(missing_ok=True)
            else:
                put(DROP,old_drop)
            reboot_service()
            failed.touch()
            raise ValueError("New release did not pass reconnect verification; restored the prior service command.") from None
        print(f"Updated background process to {offered}; connection verified.",flush=True)


if __name__=="__main__":
    try:
        main()
    except (OSError,KeyError,TypeError,ValueError,subprocess.TimeoutExpired) as exc:
        print(f"Desktop Commander update stopped: {exc}",file=sys.stderr)
        sys.exit(1)
