"""Assert HAProxy state and prove a real authenticated staging API request."""
import csv
import io
import json
import pathlib
import socket
import subprocess
import sys
import time

root = pathlib.Path(sys.argv[1])

def stats():
    with socket.socket(socket.AF_UNIX) as s:
        s.settimeout(2)
        s.connect(str(root / "stats.sock"))
        s.sendall(b"show stat\n")
        data = s.makefile().read().lstrip("# ")
    return {x["svname"]: x for x in csv.DictReader(io.StringIO(data))
            if x["pxname"] == "staging"}

def wait(primary):
    deadline = time.monotonic() + 15
    while time.monotonic() < deadline:
        try:
            rows = stats()
            if rows["simulated"]["status"] == primary and rows["real"]["status"] == "UP":
                return rows
        except OSError:
            pass
        time.sleep(.1)
    raise RuntimeError(f"did not converge to simulated={primary}: {stats()}")

def probe(via, count):
    prior = int(stats()[via]["stot"])
    for _ in range(count):
        out = subprocess.check_output(["kubectl", "--server=https://127.0.0.1:16443",
            "--tls-server-name=talos-staging-01", "--request-timeout=4s",
            "get", "--raw=/api/v1/namespaces/default"], text=True, timeout=6)
        assert json.loads(out)["metadata"]["name"] == "default"
    assert int(stats()[via]["stot"]) - prior >= count, (via, stats())
    print(f"{count} authenticated Kubernetes requests passed through {via}", flush=True)

wait("UP")
probe("simulated", 4)
t = time.monotonic()
(root / "fail").touch()
with socket.create_connection(("127.0.0.1", 16444), timeout=1):
    print("Faulted backend TCP port still accepts connections", flush=True)
row = wait("DOWN")["simulated"]
assert row["check_code"] == "503", row
print(f"Readiness 503 removed backend in {time.monotonic()-t:.2f}s", flush=True)
probe("real", 12)
t = time.monotonic()
(root / "fail").unlink()
row = wait("UP")["simulated"]
assert row["check_code"] == "200", row
print(f"Readiness 200 restored backend in {time.monotonic()-t:.2f}s", flush=True)
probe("simulated", 4)


t = time.monotonic()
(root / "timeout").touch()
with socket.create_connection(("127.0.0.1", 16444), timeout=1):
    print("Timed-out backend TCP port still accepts connections", flush=True)
row = wait("DOWN")["simulated"]
assert row["check_status"] == "L7TOUT", row
print(f"Readiness timeout removed backend in {time.monotonic()-t:.2f}s", flush=True)
probe("real", 12)
(root / "timeout").unlink()
wait("UP")
probe("simulated", 4)
