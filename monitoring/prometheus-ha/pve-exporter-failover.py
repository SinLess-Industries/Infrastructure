import http.server
import os
import ssl
import urllib.error
import urllib.parse
import urllib.request

MODE = os.environ["EXPORTER_MODE"]
BACKUP = MODE == "backup"
TLS = None
if not BACKUP:
    TLS = ssl.create_default_context(cafile="/etc/pve-exporter-failover/ca.crt")
    TLS.load_cert_chain("/etc/pve-exporter-failover/client.crt", "/etc/pve-exporter-failover/client.key")
TARGETS = {"10.42.0.63", "10.42.0.65", "10.42.0.49"}
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if BACKUP and self.client_address[0] != "10.42.0.20":
            self.send_error(403)
            return
        try:
            uri = urllib.parse.urlsplit(self.path)
            q = urllib.parse.parse_qs(uri.query, strict_parsing=True)
            if (uri.path != "/pve" or set(q) != {"target","module","cluster","node"}
                    or len(q["target"]) != 1 or q["target"][0] not in TARGETS
                    or q["module"] != ["default"] or any(q[x] not in (["0"],["1"]) for x in ("cluster","node"))):
                raise ValueError()
        except ValueError:
            self.send_error(400)
            return
        if BACKUP:
            if q["cluster"] == ["1"]: q["target"] = ["10.42.0.49"]
            endpoints = [("http://127.0.0.1:9221", None, 12)]
        else:
            endpoints = [("http://10.42.0.19:9221", None, 6), ("https://10.42.0.252:19421", TLS, 14)]
        for index,(upstream,ctx,timeout) in enumerate(endpoints):
            try:
                opener = urllib.request.build_opener(NoRedirect(), urllib.request.ProxyHandler({}), urllib.request.HTTPSHandler(context=ctx))
                with opener.open(upstream + "/pve?" + urllib.parse.urlencode(q,doseq=True), timeout=timeout) as response:
                    body=response.read(16*1024*1024+1)
                    if not body or len(body)>16*1024*1024: raise ValueError()
                    typ=response.headers.get("Content-Type","text/plain; version=0.0.4")
                if index: print("Served scrape from backup exporter",flush=True)
                self.send_response(200)
                self.send_header("Content-Type",typ)
                self.send_header("Content-Length",str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
            except (OSError,ValueError):
                continue
        self.send_error(503)
    def log_message(self,*args):
        pass

server = http.server.ThreadingHTTPServer(("10.42.0.252" if BACKUP else "127.0.0.1",19421),Handler)
if BACKUP:
    c=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    c.minimum_version=ssl.TLSVersion.TLSv1_2
    c.load_cert_chain("/etc/pve-exporter-failover/server.crt","/etc/pve-exporter-failover/server.key")
    c.load_verify_locations("/etc/pve-exporter-failover/ca.crt")
    c.verify_mode=ssl.CERT_REQUIRED
    server.socket=c.wrap_socket(server.socket,server_side=True)
server.serve_forever()
