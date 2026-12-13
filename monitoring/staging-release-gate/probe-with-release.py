#!/usr/bin/python3
import concurrent.futures as cf
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json, pathlib, socket, ssl, threading, time, urllib.error, urllib.request, urllib.parse

TARGETS = json.loads(pathlib.Path(__file__).with_name("targets.json").read_text())
DOMAIN = ".sinlessindustries.com"
CA = ssl.create_default_context()
LOCK = threading.Lock()
ROWS = {}
UPDATED = 0


class SameOrigin(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        old = urllib.parse.urlsplit(req.full_url)
        new = urllib.parse.urlsplit(newurl)
        if (new.scheme, new.netloc) != (old.scheme, old.netloc):
            raise ValueError("cross-origin redirect")
        return super().redirect_request(req, fp, code, msg, headers, newurl)


OPENER = urllib.request.build_opener(
    urllib.request.ProxyHandler({}), SameOrigin(), urllib.request.HTTPSHandler(context=CA))


def check(target):
    name, prefix, path, statuses, marker = target
    host = prefix + DOMAIN
    url = "https://" + host + path
    t = time.monotonic()
    dns, tls, status, valid = 0, 0, 0, 0
    reason = "dns"
    try:
        socket.getaddrinfo(host, 443, type=socket.SOCK_STREAM)
        dns = 1
        reason = "transport"
        try:
            res = OPENER.open(urllib.request.Request(url, headers={"User-Agent": "sinless-health/1.0"}), timeout=4)
        except urllib.error.HTTPError as error:
            res = error
        with res:
            tls, status = 1, res.code
            reason = "http"
            if status in statuses:
                reason = "content"
                if marker.encode() in res.read(384 * 1024) if marker else True:
                    valid = 1
                    reason = "ok"
    except (OSError, ValueError, EOFError, urllib.error.URLError):
        pass
    return name, (host, dns, tls, status, valid, time.monotonic() - t, reason)


def worker():
    global UPDATED
    with cf.ThreadPoolExecutor(max_workers=16) as pool:
        while True:
            start = time.monotonic()
            values = dict(pool.map(check, TARGETS))
            with LOCK:
                ROWS.update(values)
                UPDATED = time.time()
            time.sleep(max(1, 25 - (time.monotonic() - start)))


class HTTP(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/metrics":
            self.send_error(404)
            return
        with LOCK:
            rows, updated = dict(ROWS), UPDATED
        lines = [f"homelab_k8s_app_probe_last_run_seconds {updated:.0f}"]
        for name, (host, dns, tls, status, valid, latency, reason) in rows.items():
            labels = f'target="{name}",host="{host}"'
            for metric, number in (("dns_success", dns), ("tls_success", tls), ("http_status", status),
                                   ("success", valid if time.time()-updated < 90 else 0), ("duration_seconds", latency)):
                lines.append(f"homelab_k8s_app_probe_{metric}{{{labels}}} {number}")
            lines.append(f'homelab_k8s_app_probe_result{{{labels},result="{reason}"}} 1')
        for metric_file in sorted(pathlib.Path("/var/lib/staging-release-gate").glob("independent-*.prom")):
            try:
                lines.extend(metric_file.read_text().splitlines())
            except FileNotFoundError:
                pass
        body = ("\n".join(lines)+"\n").encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; version=0.0.4")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


if __name__ == "__main__":
    threading.Thread(target=worker, daemon=True).start()
    ThreadingHTTPServer(("127.0.0.1", 19644), HTTP).serve_forever()
