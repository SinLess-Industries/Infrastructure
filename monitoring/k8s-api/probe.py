import concurrent.futures, pathlib, ssl, subprocess, email.utils
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT=pathlib.Path('/etc/k8s-api-monitor')
TARGETS={'shared':'10.42.0.5','proxy-01':'10.42.0.253','proxy-02':'10.42.0.254'}
def check(name, ip):
    import http.client
    import socket
    tls=ssl.create_default_context(cafile=str(ROOT/'ca.crt'))
    tls.load_cert_chain(ROOT/'probe.pem')
    class Client(http.client.HTTPSConnection):
        def connect(self):
            self.sock=tls.wrap_socket(socket.create_connection((ip,6443),timeout=3),server_hostname='kubernetes')
    try:
        with __import__('contextlib').closing(Client('kubernetes',timeout=3)) as c:
            c.request('GET','/readyz')
            response=c.getresponse()
            return int(response.status==200 and response.read(64).strip()==b'ok')
    except (OSError,http.client.HTTPException):
        return 0

class Handler(BaseHTTPRequestHandler):
    def log_message(self,*_):
        pass
    def do_GET(self):
        if self.path!='/metrics':
            self.send_error(404)
            return
        with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
            futures={n:pool.submit(check,n,ip) for n,ip in TARGETS.items()}
            body='# TYPE homelab_k8s_api_ready gauge\n'
            for n,f in futures.items():
                body+=f'homelab_k8s_api_ready{{endpoint="{n}"}} {f.result()}\n'
        body+='# TYPE homelab_k8s_api_probe_certificate_expiry_seconds gauge\n'
        date=subprocess.check_output(['openssl','x509','-in',str(ROOT/'probe.pem'),'-noout','-enddate'],text=True,timeout=2).strip().split('=',1)[1]
        expiry=email.utils.parsedate_to_datetime(date).timestamp()
        body+=f'homelab_k8s_api_probe_certificate_expiry_seconds{{endpoint="collector"}} {expiry:.0f}\n'
        expiries=ROOT/'proxy-expiry'
        if expiries.exists():
            for line in expiries.read_text().splitlines():
                name,val=line.split()
                if name in ('proxy-01','proxy-02') and val.isdigit():
                    body+=f'homelab_k8s_api_probe_certificate_expiry_seconds{{endpoint="{name}"}} {val}\n'
        self.send_response(200)
        self.send_header('Content-Type','text/plain; version=0.0.4')
        self.end_headers()
        self.wfile.write(body.encode())
ThreadingHTTPServer(('127.0.0.1',19643),Handler).serve_forever()
