#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
cd "$(dirname "$0")/.."
ns=staging-gateway-check
tmp=$(mktemp -d); pf=; created=0
k(){ kubectl --request-timeout=15s "$@"; }
cleanup(){ [[ -z $pf ]] || kill "$pf" 2>/dev/null || true; if ((created)); then k delete ns "$ns" --ignore-not-found --wait=false >/dev/null; fi; rm -rf "$tmp"; }
trap cleanup EXIT
k apply --server-side -k kubernetes/apps/networking/gateway-api
kubectl wait --for=condition=Established crd/gateways.gateway.networking.k8s.io crd/httproutes.gateway.networking.k8s.io --timeout=60s
kubectl wait --for=condition=Accepted gatewayclass/istio --timeout=90s
k create ns "$ns"; created=1
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=staging-route-ca -keyout "$tmp/ca.key" -out "$tmp/ca.crt" 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj /CN=route.example.invalid -keyout "$tmp/site.key" -out "$tmp/site.csr" 2>/dev/null
printf 'subjectAltName=DNS:route.example.invalid,DNS:unknown.example.invalid\nextendedKeyUsage=serverAuth\n' >"$tmp/ext"
openssl x509 -req -CA "$tmp/ca.crt" -CAkey "$tmp/ca.key" -days 1 -in "$tmp/site.csr" -extfile "$tmp/ext" -out "$tmp/site.crt" 2>/dev/null
k -n "$ns" create secret tls gateway-cert --cert="$tmp/site.crt" --key="$tmp/site.key"
k -n "$ns" apply -f kubernetes/staging/gitops/gateway-check/fixtures.yaml
base=kubernetes/staging/gitops/gateway-check
k apply -k "$base/base"
kubectl -n "$ns" wait --for=condition=Programmed gateway/fixture --timeout=150s
k -n "$ns" get svc fixture-istio -o json |jq -e '.spec.type=="ClusterIP" and (.spec.externalIPs // [] | length)==0 and all(.spec.ports[]; .nodePort==null)' >/dev/null
kubectl -n "$ns" port-forward --address 127.0.0.1 svc/fixture-istio :443 >"$tmp/forward" 2>&1 & pf=$!
for i in {1..20}; do port=$(sed -n 's/^Forwarding from 127[.]0[.]0[.]1:\([0-9]*\) -> [0-9]*$/\1/p' "$tmp/forward"); [[ -z $port ]] || break; sleep 1; done
[[ $port =~ ^[0-9]+$ ]]
probe(){ curl --noproxy '*' -fsS --max-time 5 --cacert "$tmp/ca.crt" --resolve "route.example.invalid:$port:127.0.0.1" "https://route.example.invalid:$port/"; }
verify(){ for i in {1..24}; do if [[ $(probe 2>/dev/null || true) == "$1" ]]; then return; fi; sleep 2; done; return 1; }
verify backend-a
echo 'Base route served backend A over trusted HTTPS.'
k apply -k "$base/patched"
verify backend-b
echo 'Rendered Kustomize patch now serves backend B over trusted HTTPS.'
if status=$(curl --noproxy '*' -sS --max-time 5 --cacert "$tmp/ca.crt" --resolve "unknown.example.invalid:$port:127.0.0.1" -o "$tmp/unknown" -w '%{http_code}' "https://unknown.example.invalid:$port/"); then
  [[ $status == 404 ]]
else
  [[ $status == 000 ]]
fi
echo GATEWAY_ROUTE_PATCH_PASS
