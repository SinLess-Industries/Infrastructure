import ipaddress
import json
import ssl
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

NODES = ("10.42.0.248", "10.42.0.249", "10.42.0.250")
ROOT = Path("/etc/catalog")
API_ENDPOINTS = ("https://kubernetes.default.svc", "https://10.42.0.5:6443", "https://10.42.0.241:6443", "https://10.42.0.242:6443")
TLS = ssl.create_default_context(cafile=str(ROOT / "ca.crt"))
KTLS = ssl.create_default_context(cafile="/var/run/kube/ca.crt")
JWT = Path("/var/run/kube/token").read_text().strip()
SERVICES = json.loads((ROOT / "talos-services.json").read_text())

def request(url, tls, headers=None, data=None, method=None):
    req = urllib.request.Request(url, data=None if data is None else json.dumps(data).encode(),
                                 headers={"Content-Type":"application/json", **(headers or {})}, method=method)
    with urllib.request.urlopen(req, context=tls, timeout=4) as response:
        content = response.read()
    return json.loads(content) if content else None

def kube(path):
    for api in API_ENDPOINTS:
        try:
            return request(api + path, KTLS, {"Authorization": "Bearer " + JWT})
        except urllib.error.HTTPError as error:
            if error.code < 500:
                raise
        except OSError:
            continue
    raise OSError("Kubernetes API unavailable on all configured endpoints")

def vault_token():
    for node in NODES:
        try:
            base = "https://" + node + ":8200/v1"
            login = request(base + "/auth/talos-eso/login", TLS,
                            data={"role":"talos-catalog-sync", "jwt":JWT})
            return request(base + "/consul/creds/talos-catalog-sync", TLS,
                           {"X-Vault-Token":login["auth"]["client_token"]})["data"]["token"]
        except (OSError, ValueError, KeyError):
            continue
    sys.exit("No Vault peer could issue the scoped Consul credential.")

def endpoint(item):
    ns, svc, port = (item[k] for k in ("namespace","service","port"))
    obj = kube(f"/api/v1/namespaces/{ns}/services/{svc}")
    if not any(p["port"] == port and p.get("protocol","TCP") == "TCP" for p in obj["spec"]["ports"]):
        raise ValueError("Approved TCP port not present")
    addr = obj["spec"]["clusterIP"]
    if addr == "None":
        data = kube(f"/apis/discovery.k8s.io/v1/namespaces/{ns}/endpointslices?labelSelector=kubernetes.io%2Fservice-name%3D{svc}")
        ready = {a for sl in data["items"] if sl["addressType"] == "IPv4" for ep in sl["endpoints"]
                 if ep["conditions"].get("ready",False) and not ep["conditions"].get("terminating",False)
                 for a in ep["addresses"]}
        if not ready:
            return None
        if len(ready) != 1:
            raise ValueError("Headless service must have exactly one ready IPv4 endpoint")
        addr = next(iter(ready))
    return str(ipaddress.IPv4Address(addr))

token = vault_token()
failures = 0
for item in SERVICES:
    name = item["name"]
    rid = "talos-" + name
    try:
        addr = endpoint(item)
    except urllib.error.HTTPError as error:
        if error.code == 404:
            addr = None
        else:
            print(f"{name}: Kubernetes HTTP {error.code}", file=sys.stderr)
            failures += 1
            continue
    except (OSError, ValueError, KeyError):
        print(f"{name}: could not validate Kubernetes endpoint", file=sys.stderr)
        failures += 1
        continue
    data = {"ID":rid,"Name":name,"Address":addr,"Port":item["port"],
            "Tags":["talos","k8s-prod","kubernetes-only"],"Meta":{"cluster":"k8s-prod",
            "namespace":item["namespace"],"kubernetes_service":item["service"]}}
    for node in NODES:
        try:
            path = "/agent/service/register" if addr else "/agent/service/deregister/" + rid
            # A newly minted ACL token can take a moment to reach followers.
            for attempt in range(5):
                try:
                    request("https://" + node + ":8501/v1" + path, TLS, {"X-Consul-Token":token},
                            data=data if addr else None, method="PUT")
                    break
                except urllib.error.HTTPError as error:
                    if error.code != 403 or attempt == 4:
                        raise
                    time.sleep(1.5)
        except urllib.error.HTTPError as error:
            if not addr and error.code == 404:
                continue
            failures += 1
            print(f"{name} on {node}: Consul HTTP {error.code}", file=sys.stderr)
        except OSError:
            failures += 1
            print(f"{name} on {node}: Consul unavailable", file=sys.stderr)
    print(f"{name}: {addr or 'no live endpoint'}", flush=True)
if failures:
    sys.exit(f"Catalog refresh completed with {failures} error(s).")
print(f"Synchronized {len(SERVICES)} approved services to three Consul servers.", flush=True)
