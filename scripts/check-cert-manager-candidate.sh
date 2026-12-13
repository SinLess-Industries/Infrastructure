#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
[[ ${1:-} =~ ^[a-f0-9]{64}$ ]]
rev=$1
cd "$(dirname "$0")/.."
version=$(git show "$rev:kubernetes/apps/security/cert-manager/helmrelease.yaml" | sed -n 's/^      version: //p' | tr -d '"')
[[ "$version" =~ ^v1[.]21[.](0|[1-9][0-9]*)$ ]]
verify(){
  local digest
  digest=$(kubectl -n flux-system get ocirepository private-docs-candidate -o json |
    jq -er --arg rev "main@sha256:$rev" 'select(.status.artifact.metadata["org.opencontainers.image.revision"]==$rev)|.status.artifact.revision')
  kubectl -n flux-system get ks cert-manager-candidate -o json | jq -e --arg digest "$digest" '
    .status.lastAppliedRevision==$digest and .metadata.generation==.status.observedGeneration and
    any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
  kubectl -n staging-cert-manager get hr cert-manager -o json | jq -e --arg v "$version" '
    .spec.chart.spec.version==$v and .status.lastAttemptedRevision==$v and
    .metadata.generation==.status.observedGeneration and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
}
for attempt in {1..48}; do
  if verify; then break; fi
  [[ $attempt != 48 ]] || exit 1
  sleep 5
done
scripts/check-cert-manager-staging.sh
verify
echo "cert-manager $version passed on exact candidate $rev"
