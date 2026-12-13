#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
[[ $# == 1 && $1 =~ ^[a-f0-9]{64}$ ]]
root=$(cd "$(dirname "$0")/.." && pwd)
k(){ kubectl --request-timeout=10s "$@"; }
n(){ k -n staging-nats "$@"; }
verify(){
  local digest
  digest=$(k -n flux-system get ocirepository private-docs-candidate -o json |
    jq -er --arg rev "main@sha256:$1" 'select(.status.artifact.metadata["org.opencontainers.image.revision"]==$rev)|.status.artifact.revision')
  k -n flux-system get ks nats-candidate -o json |
    jq -e --arg rev "$digest" '.status.lastAppliedRevision==$rev and .status.observedGeneration==.metadata.generation and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
}
p= port= created=false
d=$(mktemp -d)
stream="STAGING_$(openssl rand -hex 8 | tr 'a-f' 'A-F')"
forward(){
  : >"$d/ports"
  n port-forward --address 127.0.0.1 pod/nats-0 :4222 >"$d/ports" 2>&1 & p=$!
  for i in {1..20}; do
    port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> 4222$/\1/p' "$d/ports")
    [[ -z $port ]] || return 0
    kill -0 "$p" || { cat "$d/ports" >&2; return 1; }
    sleep 1
  done
  return 1
}
probe(){ python3 "$root/scripts/staging-nats-probe.py" "$1" "$port" "$stream"; }
trap 'if $created && [[ -n $port ]]; then probe cleanup || :; fi; [[ -z $p ]] || kill "$p" 2>/dev/null || :; rm -rf "$d"' EXIT
verify "$1"
uid=$(n get pod nats-0 -o jsonpath='{.metadata.uid}')
claim=$(n get pvc nats-js-nats-0 -o jsonpath='{.metadata.uid}:{.spec.volumeName}')
[[ $claim == *:staging-nats-fixture ]]
forward
probe reject
created=true
probe write
kill "$p"; wait "$p" || :; p=; port=
n delete pod nats-0 --wait=false
for i in {1..100}; do
  next=$(n get pod nats-0 -o jsonpath='{.metadata.uid}' 2>/dev/null || :)
  [[ -z $next || $next == "$uid" ]] || break
  sleep 2
done
[[ -n $next && $next != "$uid" ]]
kubectl -n staging-nats wait --for=condition=Ready pod/nats-0 --timeout=90s
[[ $(n get pvc nats-js-nats-0 -o jsonpath='{.metadata.uid}:{.spec.volumeName}') == "$claim" ]]
forward
probe verify
probe cleanup
created=false
verify "$1"
echo 'NATS accepted a synthetic message; a consumer read it after pod replacement on the same PVC.'
