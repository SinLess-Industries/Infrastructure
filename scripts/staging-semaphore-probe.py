"""Run one local-only staging Semaphore task through its HTTP API."""
from http.cookiejar import CookieJar
from pathlib import Path
from urllib.request import Request, build_opener, HTTPCookieProcessor
from urllib.error import HTTPError
import json, sys, time

phase, port, marker, statefile = sys.argv[1:]
assert phase in {"run", "verify", "cleanup"}
base = f"http://127.0.0.1:{int(port)}/api"
client = build_opener(HTTPCookieProcessor(CookieJar()))
def req(path, value=None, method=None):
    data = None if value is None else json.dumps(value).encode()
    request = Request(base + path, data=data, headers={"Content-Type": "application/json"}, method=method)
    try:
        with client.open(request, timeout=12) as reply:
            raw = reply.read()
            return json.loads(raw) if raw else None
    except HTTPError as exc:
        raise RuntimeError(f"{request.get_method()} {path}: HTTP {exc.code}: {exc.read(512).decode(errors='replace')}") from None

try:
    req("/projects")
except RuntimeError as exc:
    assert "HTTP 401" in str(exc) or "HTTP 403" in str(exc)
else:
    raise AssertionError("Anonymous user could read projects")
password = (Path.home() / "Projects/Infrastructure/.local/staging-semaphore/admin").read_text()
req("/auth/login", {"auth": "pilot-admin", "password": password})
assert req("/user")
f = Path(statefile)
if phase == "run":
    pid = req("/projects", {"name": marker, "alert": False})["id"]
    f.write_text(json.dumps({"project": pid}))
    prefix = f"/project/{pid}"
    def add(kind, **kwargs):
        return req(prefix + "/" + kind, dict(project_id=pid, **kwargs))["id"]
    key = add("keys", name="none", type="none")
    repo = add("repositories", name=marker, git_url="/var/lib/semaphore/" + marker, git_branch="main", ssh_key_id=key)
    inv = add("inventory", name=marker, inventory="localhost ansible_connection=local\n", type="static", ssh_key_id=key)
    env = add("environment", name=marker, json="{}", env="{}")
    template = add("templates", name=marker, inventory_id=inv, repository_id=repo, environment_id=env, playbook="probe.yml", app="ansible", arguments="[]", type="")
    tid = req(prefix + "/tasks", {"template_id": template})["id"]
    f.write_text(json.dumps({"project": pid, "task": tid}))
    for _ in range(60):
        if req(f"{prefix}/tasks/{tid}")["status"] == "success":
            break
        state = req(f"{prefix}/tasks/{tid}")["status"]
        if state not in {"starting", "waiting", "running", "stopping"}:
            raise RuntimeError(f"Task ended with {state}: {req(f'{prefix}/tasks/{tid}/output')}")
        time.sleep(2)
    else:
        raise RuntimeError("Staging task did not finish")
else:
    ids = json.loads(f.read_text())
    p = f"/project/{ids['project']}"
    if phase == "cleanup":
        req(p, method="DELETE")
        sys.exit(0)
    tid = ids["task"]
    assert req(f"{p}/tasks/{tid}")["status"] == "success"
    assert "STAGING_SEMAPHORE_OK" in json.dumps(req(f"{p}/tasks/{tid}/output"))
