#!/usr/bin/env bash
set -euo pipefail
export KUBECONFIG=$HOME/.kube/k8s-staging
[[ $(kubectl config current-context) == admin@k8s-staging ]]
[[ ${1:-} =~ ^[a-f0-9]{64}$ ]]
rev=$1
cd "$(dirname "$0")/.."
version=$(git show "$rev:kubernetes/apps/security/external-secrets/release.yaml" | sed -n 's/^      version: //p' | tr -d '"')
[[ "$version" =~ ^2[.]15[.](0|[1-9][0-9]*)$ ]]
verify(){
  local digest
  digest=$(kubectl -n flux-system get ocirepository private-docs-candidate -o json |
    jq -er --arg rev "main@sha256:$rev" 'select(.status.artifact.metadata["org.opencontainers.image.revision"]==$rev)|.status.artifact.revision')
  kubectl -n flux-system get ks external-secrets-candidate -o json | jq -e --arg digest "$digest" '
    .status.lastAppliedRevision==$digest and .metadata.generation==.status.observedGeneration and
    any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
  kubectl -n staging-external-secrets get hr external-secrets -o json | jq -e --arg v "$version" '
    .spec.chart.spec.version==$v and .status.lastAttemptedRevision==$v and
    .metadata.generation==.status.observedGeneration and any(.status.conditions[];.type=="Ready" and .status=="True")' >/dev/null
}
for attempt in {1..48}; do
  if verify; then break; fi
  [[ $attempt != 48 ]] || exit 1
  sleep 5
done
kubectl -n staging-external-secrets get svc eso-vault-fixture -o json | jq -e '
  .spec.type=="ClusterIP" and .spec.selector.app=="eso-vault-fixture" and
  (.spec.externalIPs // [] | length)==0 and (.spec.ports | map(.port))==[8200]
' >/dev/null
bash scripts/check-external-secrets-staging.sh
verify
echo "External Secrets $version passed staging on $rev."
