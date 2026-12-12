import json
import ssl
import sys
import urllib.error
import urllib.request
from pathlib import Path

vault_peers = ("10.42.0.248", "10.42.0.249", "10.42.0.250")
vault_context = ssl.create_default_context(cafile="/etc/vault-trust/ca.crt")
kube_host = "https://10.42.0.5:6443"
kube_audience = "https://10.42.0.246:6443"
kube_token = Path("/var/run/issuer/token").read_text().strip()
kube_ca = Path("/var/run/issuer/ca.crt").read_text()

def request(url, body=None, token=None):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["X-Vault-Token"] = token
    req = urllib.request.Request(url, headers=headers,
                                 data=json.dumps(body).encode() if body is not None else None)
    with urllib.request.urlopen(req, context=vault_context, timeout=8) as response:
        data = response.read()
        return json.loads(data) if data else None

# Keep Vault's credential valid after the refresh Job and its pod exit.
issuer_context = ssl.create_default_context(cafile="/var/run/issuer/ca.crt")
issuer_req = urllib.request.Request(
    kube_host + "/api/v1/namespaces/security/serviceaccounts/vault-token-minter/token",
    data=json.dumps({
        "apiVersion": "authentication.k8s.io/v1", "kind": "TokenRequest",
        "spec": {"audiences": [kube_audience], "expirationSeconds": 3600},
    }).encode(),
    headers={"Content-Type": "application/json", "Authorization": "Bearer " + kube_token},
)
try:
    with urllib.request.urlopen(issuer_req, context=issuer_context, timeout=8) as response:
        minter_token = json.load(response)["status"]["token"]
except (OSError, KeyError, ValueError) as error:
    detail = error.code if isinstance(error, urllib.error.HTTPError) else type(error).__name__
    sys.exit(f"Kubernetes issuer TokenRequest failed: {detail}")

for host in vault_peers:
    base = f"https://{host}:8200/v1"
    try:
        health = request(base + "/sys/health")
        if health["sealed"] or health["standby"]:
            continue
        login = request(base + "/auth/talos-eso/login",
                        {"role": "kubernetes-engine-issuer", "jwt": kube_token})
        request(base + "/kubernetes/config",
                {"kubernetes_host": kube_host, "kubernetes_ca_cert": kube_ca,
                 "service_account_jwt": minter_token, "disable_local_ca_jwt": True},
                login["auth"]["client_token"])
        print(f"Refreshed the Vault Kubernetes issuer on {host}.", flush=True)
        break
    except (OSError, KeyError, ValueError) as error:
        detail = error.code if isinstance(error, urllib.error.HTTPError) else type(error).__name__
        print(f"Issuer refresh via {host} did not complete: {detail}", file=sys.stderr)
else:
    sys.exit("Could not refresh Kubernetes issuer through any Vault peer.")
