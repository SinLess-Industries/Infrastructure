#!/usr/bin/env bash
set -euo pipefail
export PATH=/run/current-system/sw/bin:$PATH
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
rev=${1:?candidate Git revision required}
[[ $rev =~ ^[a-f0-9]{64}$ ]]
cd "$(dirname "$0")/.."
path=kubernetes/apps/networking/cloudflared
tmp=$(mktemp -d)
ns=staging-tunnel-check-$(date +%s)
k(){ kubectl --request-timeout=12s "$@"; }
created=0
cleanup(){ if ((created)); then k delete ns "$ns" --wait=false >/dev/null || true; fi; rm -rf "$tmp"; }
trap cleanup EXIT
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=staging-test-ca -keyout "$tmp/ca.key" -out "$tmp/ca.crt" 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj /CN=origin -keyout "$tmp/tls.key" -out "$tmp/app.csr" 2>/dev/null
printf 'subjectAltName=DNS:origin\nextendedKeyUsage=serverAuth\n' >"$tmp/ext"
openssl x509 -req -days 1 -CA "$tmp/ca.crt" -CAkey "$tmp/ca.key" -in "$tmp/app.csr" -out "$tmp/tls.crt" -extfile "$tmp/ext" 2>/dev/null
k create ns "$ns"; created=1
k label ns "$ns" pod-security.kubernetes.io/enforce=restricted
k -n "$ns" create configmap unifi-ca --from-file="$tmp/ca.crt"
k -n "$ns" create secret tls origin-tls --cert="$tmp/tls.crt" --key="$tmp/tls.key"
cat >"$tmp/nginx.conf" <<'NGINX'
server {
  listen 8443 ssl;
  ssl_certificate /fixture/tls.crt;
  ssl_certificate_key /fixture/tls.key;
  location / { return 200 'staging-tunnel-origin'; }
}
NGINX
k -n "$ns" create configmap origin-config --from-file=default.conf="$tmp/nginx.conf"
cat >"$tmp/ingress.yaml" <<'YAML'
ingress:
  - hostname: test.example.invalid
    service: https://origin:8443
    originRequest:
      originServerName: origin
      caPool: /etc/cloudflared/unifi-origin/ca.crt
      noTLSVerify: false
  - service: http_status:404
YAML
k -n "$ns" create configmap tunnel-config --from-file="$tmp/ingress.yaml"
cat <<'YAML' | k -n "$ns" apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: origin
  labels: {app: origin}
spec:
  automountServiceAccountToken: false
  securityContext: {runAsNonRoot: true, runAsUser: 101, seccompProfile: {type: RuntimeDefault}}
  containers:
    - name: nginx
      image: docker.io/nginxinc/nginx-unprivileged@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03
      securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: [ALL]}}
      volumeMounts:
        - {name: tls, mountPath: /fixture, readOnly: true}
        - {name: conf, mountPath: /etc/nginx/conf.d, readOnly: true}
      readinessProbe: {tcpSocket: {port: 8443}}
  volumes:
    - {name: tls, secret: {secretName: origin-tls}}
    - {name: conf, configMap: {name: origin-config}}
---
apiVersion: v1
kind: Service
metadata: {name: origin}
spec:
  type: ClusterIP
  selector: {app: origin}
  ports: [{port: 8443, targetPort: 8443}]
YAML
kubectl -n "$ns" wait --for=condition=Ready pod/origin --timeout=95s
mkdir "$tmp/render"
git archive "$rev" "$path" | tar -xf - -C "$tmp/render"
kustomize build "$tmp/render/$path" | yq -o=json '.' | jq -e '
  .spec.template.spec as $s | $s.containers[0] as $c |
  ($c.volumeMounts | map(select(.name=="unifi-origin-ca" and .mountPath=="/etc/cloudflared/unifi-origin" and .readOnly==true))) as $mount |
  ($s.volumes | map(select(.name=="unifi-origin-ca" and .configMap.name=="unifi-ca"))) as $volume |
  select(($mount|length)==1 and ($volume|length)==1 and ($c.image|test("@sha256:[a-f0-9]{64}$"))) |
  {apiVersion:"v1",kind:"Pod",metadata:{name:"candidate"},spec:{
    restartPolicy:"Never",automountServiceAccountToken:false,securityContext:$s.securityContext,
    volumes:($volume+[{name:"test-config",configMap:{name:"tunnel-config"}}]),
    initContainers:[{name:"validate",image:$c.image,securityContext:$c.securityContext,
      args:["tunnel","--config","/fixture/ingress.yaml","ingress","validate"],
      volumeMounts:($mount+[{name:"test-config",mountPath:"/fixture",readOnly:true}])}],
    containers:[{name:"https",image:"docker.io/curlimages/curl@sha256:935d9100e9ba842cdb060de42472c7ca90cfe9a7c96e4dacb55e79e560b3ff40",
      securityContext:$c.securityContext,volumeMounts:$mount,command:["/bin/sh","-ec"],
      args:["test \"$(curl -fsS --max-time 10 --cacert /etc/cloudflared/unifi-origin/ca.crt https://origin:8443/)\" = staging-tunnel-origin; if curl -fsS --max-time 10 https://origin:8443/; then exit 1; else test $? = 60; fi; echo TUNNEL_ORIGIN_TLS_PASS"]}]
  }}' | k -n "$ns" apply -f -
if ! kubectl -n "$ns" wait --for=jsonpath='{.status.phase}'=Succeeded pod/candidate --timeout=100s; then
  k -n "$ns" logs candidate -c validate || true
  k -n "$ns" logs candidate -c https || true
  exit 1
fi
k -n "$ns" logs candidate -c validate
k -n "$ns" logs candidate -c https | grep -Fx TUNNEL_ORIGIN_TLS_PASS
printf 'Staging verified mount, ingress syntax, trusted origin and rejection without CA for %s\n' "$rev"
