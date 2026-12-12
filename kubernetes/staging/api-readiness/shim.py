"""Loopback fault fixture; forwards client TLS unchanged to the staging API."""
import http.server
import pathlib
import socket
import socketserver
import ssl
import sys
import threading
import urllib.error
import urllib.request

root = pathlib.Path(sys.argv[1])
backend = ("10.42.0.66", 6443)
ca = ssl.create_default_context(cafile=str(root / "staging-ca.crt"))

class Health(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        code = 503
        if (root / "timeout").exists():
            threading.Event().wait(5)
            return
        if self.path != "/readyz":
            code = 404
        elif not (root / "fail").exists():
            try:
                req = urllib.request.Request("https://10.42.0.66:6443/readyz",
                    headers={"Authorization": self.headers.get("Authorization", "")})
                with urllib.request.urlopen(req, context=ca, timeout=2) as res:
                    code = res.status
            except (OSError, ValueError):
                pass
        self.send_response(code)
        self.end_headers()
    def log_message(self, *_):
        pass

class Relay(socketserver.BaseRequestHandler):
    @staticmethod
    def copy(src, dst):
        try:
            while data := src.recv(65536):
                dst.sendall(data)
        except OSError:
            pass
        finally:
            try:
                dst.shutdown(socket.SHUT_WR)
            except OSError:
                pass
    def handle(self):
        # A stalled API accepts TCP but never answers a TLS handshake.
        if (root / "fail").exists() or (root / "timeout").exists():
            threading.Event().wait(4)
            return
        with socket.create_connection(backend, timeout=4) as upstream:
            upstream.settimeout(8)
            self.request.settimeout(8)
            t = threading.Thread(target=self.copy, args=(self.request, upstream), daemon=True)
            t.start()
            self.copy(upstream, self.request)
            t.join(timeout=9)

health = http.server.ThreadingHTTPServer(("127.0.0.1", 16445), Health)
tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
tls.load_cert_chain(root / "cert.pem", root / "key.pem")
health.socket = tls.wrap_socket(health.socket, server_side=True)
threading.Thread(target=health.serve_forever, daemon=True).start()
with socketserver.ThreadingTCPServer(("127.0.0.1", 16444), Relay) as relay:
    relay.daemon_threads = True
    relay.serve_forever()
