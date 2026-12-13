#!/usr/bin/env bash
set -euo pipefail
umask 077
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
[[ $# == 1 && $1 =~ ^[a-f0-9]{64}$ ]]
k(){ kubectl --request-timeout=15s "$@"; }
n(){ k -n staging-qdrant "$@"; }
check_revision(){
  local live
  live=$(k -n flux-system get ocirepository private-docs-candidate -o json | jq -er --arg r "main@sha256:$1" 'select(.status.artifact.metadata["org.opencontainers.image.revision"]==$r)|.status.artifact.revision')
  k -n flux-system get kustomization qdrant-candidate -o json | jq -e --arg r "$live" '.status.lastAppliedRevision==$r and .status.observedGeneration==.metadata.generation and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
}
check_revision "$1"
[[ $(n get pvc storage-qdrant-0 -o jsonpath='{.spec.volumeName}') == staging-qdrant-fixture ]]
d=$(mktemp -d)
p= port= collection=gitops_gate_${1:0:12}_$(date +%s)
secret=$HOME/Projects/Infrastructure/.local/staging-qdrant/token
[[ -s "$secret" ]]
printf 'header = "api-key: %s"\n' "$(tr -d '\n' < "$secret")" > "$d/curl"
call(){ curl -q -K "$d/curl" -fsS --max-time 8 "$@" "http://127.0.0.1:$port/$path"; }
clean(){
  if [[ -n $port && -n $p ]]; then path="collections/$collection"; call -X DELETE >/dev/null 2>&1 || :; fi
  [[ -z $p ]] || kill "$p" 2>/dev/null || :
  rm -rf "$d"
}
trap clean EXIT
forward(){
  : > "$d/ports"
  n port-forward --address 127.0.0.1 pod/qdrant-0 :6333 > "$d/ports" 2>&1 & p=$!
  port=
  for i in {1..15}; do
    port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> 6333$/\1/p' "$d/ports")
    [[ -z $port ]] || break
    kill -0 "$p"; sleep 1
  done
  [[ $port =~ ^[0-9]+$ ]]
}
forward
[[ $(curl -s --max-time 5 -o /dev/null -w '%{http_code}' "http://127.0.0.1:$port/collections") =~ ^(401|403)$ ]]
path="collections/$collection"
call -X PUT -H 'Content-Type: application/json' -d '{"vectors":{"size":3,"distance":"Cosine"}}' | jq -e '.result==true' >/dev/null
path="collections/$collection/points?wait=true"
call -X PUT -H 'Content-Type: application/json' -d '{"points":[{"id":1,"vector":[1,0,0],"payload":{"marker":"staging-only"}},{"id":2,"vector":[0,1,0]}]}' | jq -e '.result.status=="completed"' >/dev/null
query(){
  path="collections/$collection/points/query"
  call -X POST -H 'Content-Type: application/json' -d '{"query":[1,0,0],"limit":1,"with_payload":true}' |
    jq -e '.result.points[0]|.id==1 and .payload.marker=="staging-only" and .score>0.99' >/dev/null
}
query
old=$(n get pod qdrant-0 -o jsonpath='{.metadata.uid}')
kill "$p" 2>/dev/null || :; p= port=
n delete pod qdrant-0 --wait=true --timeout=75s
for i in {1..30}; do
 new=$(n get pod qdrant-0 -o jsonpath='{.metadata.uid}' 2>/dev/null || :)
 [[ -n $new && $new != "$old" ]] && break
 sleep 2
done
[[ -n $new && $new != "$old" ]]
n wait --for=condition=ready pod/qdrant-0 --timeout=120s
forward
query
check_revision "$1"
echo 'Qdrant authentication, insert, vector search, and persistence after pod replacement passed.'
