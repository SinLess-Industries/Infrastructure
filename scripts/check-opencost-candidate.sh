#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
[[ $# == 1 && $1 =~ ^[a-f0-9]{64}$ ]]
k(){ kubectl --request-timeout=12s "$@"; }
verify(){
  local source digest
  source=$(k -n flux-system get ocirepository private-docs-candidate -o json)
  digest=$(jq -er --arg r "main@sha256:$1" 'select(.status.artifact.metadata["org.opencontainers.image.revision"]==$r)|.status.artifact.revision' <<<"$source")
  k -n flux-system get kustomization opencost-candidate -o json | jq -e --arg rev "$digest" '.status.lastAppliedRevision==$rev and .status.observedGeneration==.metadata.generation and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
}
verify "$1"
d=$(mktemp -d)
p=
trap '[[ -z $p ]] || kill "$p" 2>/dev/null || :; rm -rf -- "$d"' EXIT
k -n staging-opencost port-forward --address 127.0.0.1 svc/cost-monitoring-opencost :9003 :9090 > "$d/ports" 2>&1 & p=$!
api= ui=
for i in {1..15}; do
 api=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> 9003$/\1/p' "$d/ports")
 ui=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> 9090$/\1/p' "$d/ports")
 [[ -z $api || -z $ui ]] || break
 kill -0 "$p"; sleep 1
done
[[ $api =~ ^[0-9]+$ && $ui =~ ^[0-9]+$ ]]
curl -fsS --max-time 8 "http://127.0.0.1:$api/healthz" >/dev/null
curl -fsS --max-time 8 "http://127.0.0.1:$ui/" > "$d/ui"
grep -Fq opencost-theme "$d/ui"
# Require actual usage-derived cost for a namespace, not a 200 with empty allocations.
curl -fsS --max-time 35 "http://127.0.0.1:$api/allocation/compute?window=10m&aggregate=namespace&resolution=20s" > "$d/alloc"
jq -e '.code==200 and any(.data[]|to_entries[]; .key!="__idle__" and .key!="__unallocated__" and ((.value.totalCost // ((.value.cpuCost // 0)+(.value.ramCost // 0))) > 0))' "$d/alloc" >/dev/null
# OpenCost UI must proxy its allocation API as well.
curl -fsS --max-time 35 "http://127.0.0.1:$ui/model/allocation/compute?window=10m&aggregate=namespace&resolution=20s" > "$d/ui-alloc"
jq -e '.code==200 and (.data|length>0)' "$d/ui-alloc" >/dev/null
verify "$1"
echo 'OpenCost UI, health endpoint and nonzero namespace allocations verified.'
