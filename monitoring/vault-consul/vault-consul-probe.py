import concurrent.futures
import http.server
import json
import ssl
import time
import urllib.error
import urllib.request

PEERS = (("pve-01", "10.42.0.248"), ("pve-03", "10.42.0.249"), ("pve-04", "10.42.0.250"))
CTX = ssl.create_default_context(cafile="/etc/prometheus/vault-consul-ca.crt")
def probe(service, host, address):
    labels = f'{{service="{service}",node="{host}"}}'
    metrics = []
    def put(name, val):
        metrics.append(f'homelab_secrets_{name}{labels} {val}')
    def fetch(path):
        port = 8200 if service == "vault" else 8501
        req = urllib.request.Request(f"https://{address}:{port}{path}", headers={"Accept":"application/json"})
        with urllib.request.urlopen(req, context=CTX, timeout=3) as r:
            return json.load(r)
    start = time.monotonic()
    try:
        if service == "vault":
            state = fetch("/v1/sys/health?standbyok=true&perfstandbyok=true&sealedcode=200&uninitcode=200&haunhealthycode=200&removedcode=200")
            healthy = bool(state["initialized"] and not state["sealed"] and not state.get("removed_from_cluster", False) and state.get("ha_connection_healthy", True) is not False)
            put("vault_unsealed", int(state["initialized"] and not state["sealed"]))
            put("vault_active", int(healthy and not state["standby"]))
            put("vault_ready", int(healthy))
        else:
            leader = fetch("/v1/status/leader")
            peers = fetch("/v1/status/peers")
            if not isinstance(leader, str) or not isinstance(peers, list):
                raise ValueError("Unexpected Consul status response")
            put("consul_has_leader", int(bool(leader)))
            put("consul_is_leader", int(leader == address + ":8300"))
            put("consul_raft_peers", len(peers))
        put("probe_success", 1)
    except (OSError, ValueError, KeyError):
        put("probe_success", 0)
    put("probe_duration_seconds", round(time.monotonic() - start, 4))
    return metrics

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/metrics":
            self.send_error(404)
            return
        with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
            jobs = [pool.submit(probe, service, host, address)
                    for host,address in PEERS for service in ("vault", "consul")]
            lines = [line for job in jobs for line in job.result()]
            names = sorted({line.split("{", 1)[0] for line in lines})
            headers = [chunk for name in names for chunk in
                       (f"# HELP {name} Vault or Consul health probe: {name}.", f"# TYPE {name} gauge")]
            body = ("\n".join(headers + lines) + "\n").encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; version=0.0.4")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)
    def log_message(self, *_):
        pass
http.server.HTTPServer(("127.0.0.1", 9917), Handler).serve_forever()
