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
  kubectl -n staging-nats port-forward --address 127.0.0.1 "pod/${1:-nats-0}" :4222 >"$d/ports" 2>&1 & p=$!
  for i in {1..20}; do
    port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> 4222$/\1/p' "$d/ports")
    if [[ -n $port ]] && python3 -c 'import socket,sys; s=socket.create_connection(("127.0.0.1",int(sys.argv[1])),timeout=2); assert s.recv(5)==b"INFO "; s.close()' "$port" 2>/dev/null; then
      return 0
    fi
    kill -0 "$p" || { cat "$d/ports" >&2; return 1; }
    sleep 1
  done
  cat "$d/ports" >&2
  return 1
}
probe(){ python3 "$root/scripts/staging-nats-probe.py" "$1" "$port" "$stream"; }
trap 'if $created && [[ -n $port ]]; then probe cleanup || :; fi; [[ -z $p ]] || kill "$p" 2>/dev/null || :; rm -rf "$d"' EXIT
verify "$1"
n get sts nats -o json | jq -e '.spec.replicas==3 and .status.readyReplicas==3' >/dev/null
claims(){ n get pvc nats-js-nats-{0,1,2} -o json | jq -ce '[.items[]|[.metadata.name,.metadata.uid,.spec.volumeName]]|sort'; }
claim=$(claims)
jq -e 'length==3 and all(.[]; .[2]|test("^staging-nats-fixture(-[12])?$"))' <<<"$claim" >/dev/null
forward
probe reject
created=true
probe write
leader=
for i in {1..15}; do
  leader=$(probe leader 2>/dev/null || :)
  [[ $leader =~ ^nats-[012]$ ]] && break
  sleep 2
done
[[ $leader =~ ^nats-[012]$ ]]
uid=$(n get pod "$leader" -o jsonpath='{.metadata.uid}')
reader=nats-0
[[ $leader != "$reader" ]] || reader=nats-1
kill "$p"; wait "$p" || :; p=; port=
forward "$reader"
n delete pod "$leader" --wait=false
new_leader=
for i in {1..20}; do
  new_leader=$(probe failover 2>/dev/null || :)
  [[ $new_leader =~ ^nats-[012]$ && $new_leader != "$leader" ]] && break
  sleep 2
done
[[ $new_leader =~ ^nats-[012]$ && $new_leader != "$leader" ]]
probe verify
for i in {1..70}; do
  next=$(n get pod "$leader" -o jsonpath='{.metadata.uid}' 2>/dev/null || :)
  [[ -z $next || $next == "$uid" ]] || break
  sleep 2
done
[[ -n $next && $next != "$uid" ]]
kubectl -n staging-nats wait --for=condition=Ready "pod/$leader" --timeout=90s
[[ $(claims) == "$claim" ]]
for i in {1..15}; do
  [[ $(probe leader 2>/dev/null || :) =~ ^nats-[012]$ ]] && break
  [[ $i != 15 ]] || exit 1
  sleep 2
done
probe cleanup
created=false
verify "$1"
echo 'JetStream elected a new leader, delivered the test message, and recovered all three replicas on the same claims.'
