#!/usr/bin/env bash
set -euo pipefail
umask 077
export KUBECONFIG="$HOME/.kube/k8s-staging"
test "$(kubectl config current-context)" = admin@k8s-staging
test "$(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}')" = https://10.42.0.4:6443
k(){ kubectl --request-timeout=12s "$@"; }
ns="staging-cert-check-$(date +%s)"
d=$(mktemp -d)
pid=
cleanup(){ if [[ -n $pid ]]; then kill "$pid" 2>/dev/null || true; fi; k delete namespace "$ns" --wait=false --ignore-not-found >/dev/null || true; rm -rf "$d"; }
k create namespace "$ns"
trap cleanup EXIT
k label namespace "$ns" pod-security.kubernetes.io/enforce=restricted
k -n "$ns" apply -f - <<'YAML'
apiVersion: cert-manager.io/v1
kind: Issuer
metadata: {name: bootstrap}
spec: {selfSigned: {}}
---
apiVersion: cert-manager.io/v1
kind: Certificate
metadata: {name: test-ca}
spec:
  isCA: true
  commonName: Staging-only cert-manager acceptance CA
  secretName: test-ca
  issuerRef: {name: bootstrap, kind: Issuer}
---
apiVersion: cert-manager.io/v1
kind: Issuer
metadata: {name: test-ca}
spec:
  ca: {secretName: test-ca}
---
apiVersion: cert-manager.io/v1
kind: Certificate
metadata: {name: https}
spec:
  secretName: https
  dnsNames: [cert-check.test]
  duration: 24h
  renewBefore: 8h
  privateKey: {rotationPolicy: Always}
  issuerRef: {name: test-ca, kind: Issuer}
---
apiVersion: v1
kind: Pod
metadata:
  name: https
  labels: {app: cert-check}
spec:
  automountServiceAccountToken: false
  securityContext:
    runAsNonRoot: true
    runAsUser: 65532
    seccompProfile: {type: RuntimeDefault}
  containers:
    - name: https
      image: docker.io/library/python:3.13-alpine
      command: [python, -u, -c]
      args:
        - |
          import http.server, ssl
          class Handler(http.server.BaseHTTPRequestHandler):
              def do_GET(self):
                  self.send_response(200)
                  body = b"staging cert-manager acceptance"
                  self.send_header("Content-Length", str(len(body)))
                  self.end_headers()
                  self.wfile.write(body)
          class Server(http.server.ThreadingHTTPServer):
              def get_request(self):
                  conn, addr = super().get_request()
                  ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
                  ctx.load_cert_chain('/cert/tls.crt', '/cert/tls.key')
                  return ctx.wrap_socket(conn, server_side=True), addr
          Server(("0.0.0.0",8443), Handler).serve_forever()
      ports: [{containerPort: 8443}]
      readinessProbe: {tcpSocket: {port: 8443}}
      securityContext:
        allowPrivilegeEscalation: false
        readOnlyRootFilesystem: true
        capabilities: {drop: [ALL]}
      resources:
        requests: {cpu: 20m, memory: 32Mi}
        limits: {cpu: 200m, memory: 96Mi}
      volumeMounts: [{name: cert, mountPath: /cert, readOnly: true}]
  volumes:
    - name: cert
      secret: {secretName: https}
---
apiVersion: v1
kind: Service
metadata: {name: https}
spec:
  selector: {app: cert-check}
  ports: [{port: 443, targetPort: 8443}]
YAML
kubectl -n "$ns" wait --for=condition=Ready certificate/https pod/https --timeout=145s
k -n "$ns" get secret test-ca -o jsonpath='{.data.tls\.crt}' | base64 -d > "$d/ca"
kubectl -n "$ns" port-forward svc/https :443 >"$d/forward" 2>&1 &
pid=$!
for i in {1..20}; do port=$(sed -nE 's/^Forwarding from 127\.0\.0\.1:([0-9]+).*/\1/p' "$d/forward" | head -1); [[ -n $port ]] && break; sleep 1; done
test -n "$port"
tls(){ curl -fsS --noproxy '*' --cacert "$d/ca" --resolve "cert-check.test:$port:127.0.0.1" --max-time 5 "https://cert-check.test:$port/"; }
server(){ timeout 7 openssl s_client -connect "127.0.0.1:$port" -servername cert-check.test -verify_hostname cert-check.test -verify_return_error -CAfile "$d/ca" </dev/null 2>/dev/null | openssl x509 -noout -serial; }
secret(){ k -n "$ns" get secret https -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -noout -serial; }
key_hash(){ k -n "$ns" get secret https -o jsonpath='{.data.tls\.crt}' | base64 -d | openssl x509 -pubkey -noout | sha256sum; }
response=$(tls)
test "$response" = "staging cert-manager acceptance"
old=$(server); test "$old" = "$(secret)"; old_key=$(key_hash)
echo "Initial trusted HTTPS and served certificate verified: $old"
# Changing a certificate duration requests immediate reissuance without deleting its Secret.
k -n "$ns" patch certificate https --type=merge -p '{"spec":{"duration":"25h"}}'
for i in {1..150}; do
  new=$(secret 2>/dev/null || true)
  if [[ -n $new && $old != "$new" && $(server 2>/dev/null || true) == "$new" ]]; then
    test "$(key_hash)" != "$old_key"
    response=$(tls)
    test "$response" = "staging cert-manager acceptance"
    echo "Renewal, key rotation and live trusted HTTPS verified: $new"
    exit 0
  fi
  sleep 2
done
echo "Did not observe renewed certificate on HTTPS endpoint" >&2
exit 1
