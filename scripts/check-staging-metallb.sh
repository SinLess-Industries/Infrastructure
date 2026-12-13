#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
k(){ kubectl --request-timeout=15s "$@"; }
ns=staging-metallb-$(date +%s)
pool=$ns
tmp=$(mktemp -d); pf=; created=0
cleanup(){ [[ -z $pf ]] || kill "$pf" 2>/dev/null || true; if ((created)); then k delete ns "$ns" --wait=false >/dev/null || true; k -n staging-metallb delete ipaddresspool "$pool" --ignore-not-found >/dev/null || true; fi; rm -rf "$tmp"; }
trap cleanup EXIT
kubectl -n staging-metallb wait --for=condition=Ready helmrelease/metallb --timeout=300s
[[ -z $(k -n staging-metallb get ds -o name) ]]
[[ -z $(k get l2advertisements,bgpadvertisements -A -o name) ]]
k create ns "$ns"; created=1
k label ns "$ns" pod-security.kubernetes.io/enforce=restricted
cat <<YAML | k -n staging-metallb apply -f -
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata: {name: $pool}
spec:
  addresses: [198.18.42.11/32]
  autoAssign: false
  serviceAllocation:
    namespaces: [$ns]
YAML
cat <<YAML | k -n "$ns" apply -f -
apiVersion: apps/v1
kind: Deployment
metadata: {name: fixture}
spec:
  replicas: 1
  selector: {matchLabels: {app: fixture}}
  template:
    metadata: {labels: {app: fixture}}
    spec:
      nodeSelector: {kubernetes.io/hostname: talos-staging-worker-01}
      automountServiceAccountToken: false
      securityContext: {runAsNonRoot: true, runAsUser: 101, seccompProfile: {type: RuntimeDefault}}
      containers:
      - name: web
        image: docker.io/nginxinc/nginx-unprivileged@sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03
        ports: [{containerPort: 8080}]
        readinessProbe: {httpGet: {path: /, port: 8080}}
        securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: [ALL]}}
---
apiVersion: v1
kind: Service
metadata:
  name: fixture
  annotations: {metallb.io/address-pool: $pool}
spec:
  allocateLoadBalancerNodePorts: false
  type: LoadBalancer
  selector: {app: fixture}
  ports: [{port: 80, targetPort: 8080}]
YAML
kubectl -n "$ns" wait --for=jsonpath='{.status.loadBalancer.ingress[0].ip}'=198.18.42.11 svc/fixture --timeout=90s
echo 'MetalLB assigned the requested staging-only address.'
roll(){ kubectl -n "$ns" rollout status deployment/fixture --timeout=125s; }
probe(){
  kubectl -n "$ns" port-forward --address 127.0.0.1 service/fixture :80 >"$tmp/forward" 2>&1 & pf=$!
  local port
  for i in {1..20}; do port=$(sed -n 's/^Forwarding from 127[.]0[.]0[.]1:\([0-9]*\) -> [0-9]*$/\1/p' "$tmp/forward"); [[ -z $port ]] || break; sleep 1; done
  [[ $port =~ ^[0-9]+$ ]]
  curl -fsS --max-time 5 "http://127.0.0.1:$port/" -o "$tmp/http"
  grep -q 'Welcome to nginx' "$tmp/http"
  kill "$pf" 2>/dev/null || true; pf=
}
roll; probe
old=$(k -n "$ns" get pods -l app=fixture -o json | jq -er '[.items[]|select(.metadata.deletionTimestamp==null)][0].spec.nodeName')
[[ $old == talos-staging-worker-01 ]]
k -n "$ns" patch deploy fixture --type=merge -p '{"spec":{"template":{"spec":{"nodeSelector":{"kubernetes.io/hostname":"talos-staging-01"}}}}}'
roll; probe
now=$(k -n "$ns" get pods -l app=fixture -o json | jq -er '[.items[]|select(.metadata.deletionTimestamp==null)][0].spec.nodeName')
[[ $now == talos-staging-01 && $now != "$old" ]]
[[ $(k -n "$ns" get svc fixture -o jsonpath='{.status.loadBalancer.ingress[0].ip}') == 198.18.42.11 ]]
echo METALLB_ALLOCATION_AND_NODE_MOVE_PASS
