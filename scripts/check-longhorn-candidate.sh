#!/usr/bin/env bash
set -euo pipefail
umask 077
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
[[ ${1:-} =~ ^[a-f0-9]{64}$ ]]
rev=$1
cd "$(dirname "$0")/.."
n(){ kubectl -n staging-longhorn "$@"; }
version=$(git show "$rev:kubernetes/apps/data/longhorn/helmrelease.yaml" | sed -n 's/^      version: //p')
[[ "$version" =~ ^1[.]13[.](0|[1-9][0-9]*)$ ]]
verify(){
  local digest
  digest=$(kubectl -n flux-system get ocirepository private-docs-candidate -o json |
    jq -er --arg revision "main@sha256:$rev" 'select(.status.artifact.metadata["org.opencontainers.image.revision"]==$revision)|.status.artifact.revision')
  kubectl -n flux-system get ks longhorn-candidate -o json |
    jq -e --arg d "$digest" '.status.lastAppliedRevision==$d and .metadata.generation==.status.observedGeneration and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
  n get hr staging-longhorn -o json | jq -e --arg v "$version" '
    .spec.chart.spec.version==$v and .status.lastAttemptedRevision==$v and
    .status.observedGeneration==.metadata.generation and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
}
for attempt in {1..60}; do
  if verify; then break; fi
  [[ $attempt != 60 ]] || exit 1
  sleep 5
done
n get backuptargets.longhorn.io default -o json |
  jq -e '(.spec.backupTargetURL // "")=="" and (.spec.credentialSecret // "")==""' >/dev/null
for resource in deploy/staging-longhorn-backup svc/staging-longhorn-backup secret/staging-longhorn-backup-credentials; do
  [[ -z $(n get "$resource" --ignore-not-found -o name) ]]
done
tmp=$(mktemp -d)
pf=
cleanup(){
  [[ -z "$pf" ]] || kill "$pf" 2>/dev/null || :
  n patch backuptargets.longhorn.io default --type merge -p '{"spec":{"backupTargetURL":"","credentialSecret":"","pollInterval":"5m0s"}}' >/dev/null || :
  n delete deploy/staging-longhorn-backup svc/staging-longhorn-backup secret/staging-longhorn-backup-credentials --ignore-not-found --wait=false >/dev/null || :
  rm -rf "$tmp"
}
trap cleanup EXIT
secret=$(openssl rand -hex 32)
printf '%s' "$secret" >"$tmp/secret"
n create secret generic staging-longhorn-backup-credentials --from-literal=AWS_ACCESS_KEY_ID=staging-longhorn --from-file=AWS_SECRET_ACCESS_KEY="$tmp/secret" --from-literal=AWS_ENDPOINTS=http://staging-longhorn-backup.staging-longhorn.svc.cluster.local:9000 >/dev/null
n apply -f kubernetes/staging/gitops/longhorn/backup-fixture.yaml
kubectl -n staging-longhorn rollout status deploy/staging-longhorn-backup --timeout=180s
n port-forward --address 127.0.0.1 svc/staging-longhorn-backup :9000 >"$tmp/port" 2>&1 &
pf=$!
for attempt in {1..30}; do
  port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) -> [0-9]*$/\1/p' "$tmp/port")
  [[ -z $port ]] || break
  kill -0 "$pf"; sleep 1
done
[[ $port =~ ^[0-9]+$ ]]
printf 'user = "staging-longhorn:%s"\n' "$secret" | curl --config - --aws-sigv4 'aws:amz:us-east-1:s3' -fsS --max-time 15 -X PUT "http://127.0.0.1:$port/longhorn-staging"
unset secret
n patch backuptargets.longhorn.io default --type merge -p '{"spec":{"backupTargetURL":"s3://longhorn-staging@us-east-1/","credentialSecret":"staging-longhorn-backup-credentials","pollInterval":"15s"}}'
kubectl -n staging-longhorn wait --for=jsonpath='{.status.available}'=true backuptargets.longhorn.io/default --timeout=120s
bash scripts/check-staging-longhorn.sh --backup-restore
verify
echo "Longhorn $version passed staging for $rev."
