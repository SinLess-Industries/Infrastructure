#!/usr/bin/env bash
set -euo pipefail
umask 077
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
ns=staging-kiali-mesh
kubectl -n staging-kiali wait --for=condition=Ready helmrelease/kiali --timeout=180s
for dep in mesh-client mesh-echo; do kubectl -n "$ns" rollout status "deployment/$dep" --timeout=120s; done
scratch=$(mktemp -d)
pf='' traffic=''
cleanup(){
  [[ -z "$traffic" ]] || kill "$traffic" 2>/dev/null || :
  [[ -z "$pf" ]] || kill "$pf" 2>/dev/null || :
  rm -rf "$scratch"
}
trap cleanup EXIT
kubectl -n staging-kiali port-forward --address 127.0.0.1 deploy/kiali :20001 >"$scratch/pf" 2>&1 & pf=$!
for attempt in {1..30}; do
  port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> [0-9]*$/\1/p' "$scratch/pf")
  [[ -z $port ]] || break
  kill -0 "$pf"; sleep 1
done
[[ $port =~ ^[0-9]+$ ]]
base="http://127.0.0.1:$port/kiali"
graph="$base/api/namespaces/graph?namespaces=$ns&graphType=workload&duration=120s"
[[ $(curl -sS --max-time 5 -o /dev/null -w '%{http_code}' "$graph") == 401 ]]
kubectl -n staging-kiali create token staging-kiali-viewer --duration=10m | tr -d '\n' >"$scratch/token"
curl -fsS --max-time 10 -c "$scratch/cookie" --data-urlencode token@"$scratch/token" "$base/api/authenticate" >/dev/null
curl -fsS --max-time 10 -b "$scratch/cookie" "$base/api/namespaces" | jq -e --arg ns "$ns" 'map(.name)==[$ns]' >/dev/null
kubectl -n "$ns" exec deploy/mesh-client -c app -- sh -ec '
for i in $(seq 1 60); do
  wget -q -T 4 -O /dev/null http://mesh-echo:9898/
  if error=$(wget -T 4 -S -O /dev/null http://mesh-echo:9898/status/503 2>&1); then exit 1; fi
  echo "$error" | grep -q "503 Service Unavailable"
  sleep 1
done' >"$scratch/traffic" 2>&1 & traffic=$!
for attempt in {1..26}; do
  if curl -fsS --max-time 10 -b "$scratch/cookie" "$graph" >"$scratch/graph" &&
     jq -e '
      .elements as $g |
      ([$g.nodes[].data|select(.workload=="mesh-client")][0].id) as $from |
      ([$g.nodes[].data|select(.workload=="mesh-echo" and any(.destServices[]?;.name=="mesh-echo"))][0].id) as $to |
      $from!=null and $to!=null and
      any($g.edges[].data;.source==$from and .target==$to and .healthStatus=="Failure" and
        (.traffic.rates.http5xx|tonumber)>0 and (.traffic.responses|has("200") and has("503")))
     ' "$scratch/graph" >/dev/null; then
    wait "$traffic"; traffic=''
    echo 'Kiali staging passed: anonymous access rejected, viewer scoped to staging mesh, both workloads and the traffic edge visible, deliberate HTTP 503 classified as Failure.'
    exit 0
  fi
  if ! kill -0 "$traffic" 2>/dev/null; then wait "$traffic"; traffic=''; fi
  sleep 5
done
echo 'Kiali did not report both workloads, their traffic edge, and a deliberate HTTP 503.' >&2
exit 1
